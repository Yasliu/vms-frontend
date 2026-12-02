import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vms_frontend/core/network/api_exception.dart';
import 'package:vms_frontend/models/fleet/maintenance_record.dart';

import '../../support/fake_fleet.dart';
import '../../support/fake_vehicle_repository.dart';
import '../../support/test_app.dart';

void main() {
  late FakeVehicleRepository vehicles;
  late FakeFleet fleet;

  Future<void> open(WidgetTester tester, {Size size = const Size(1440, 900)}) =>
      openSection(tester, vehicles, fleet, section: 'Maintenance', size: size);

  setUp(() {
    vehicles = FakeVehicleRepository([sampleVehicle()]);
    fleet = FakeFleet(
      vehicles: vehicles,
      maintenance: FakeMaintenanceRepository([
        sampleMaintenance(
          id: 1,
          description: 'Oil change',
          scheduledDays: -5,
          overdue: true,
        ),
        sampleMaintenance(
          id: 2,
          description: 'Gearbox',
          status: MaintenanceStatus.inProgress,
          scheduledDays: 0,
        ),
        sampleMaintenance(
          id: 3,
          description: 'Brakes',
          status: MaintenanceStatus.completed,
          scheduledDays: -20,
          cost: 450.5,
        ),
      ]),
    );
  });

  testWidgets('lists records with status, overdue flag and cost', (
    tester,
  ) async {
    await open(tester);

    expect(find.text('Oil change'), findsOneWidget);
    expect(find.text('Overdue'), findsWidgets);
    expect(find.text('In progress'), findsOneWidget);
    expect(find.textContaining('Cost 450.50'), findsOneWidget);
    expect(find.text('Showing 1–3 of 3 records'), findsOneWidget);
  });

  testWidgets('filters: status, overdue only, and search', (tester) async {
    await open(tester);

    await choose(tester, 'On time or overdue', 'Overdue only');
    expect(fleet.maintenance.queries.last['overdue'], isTrue);
    expect(find.text('Oil change'), findsOneWidget);
    expect(find.text('Gearbox'), findsNothing);

    await choose(tester, 'Overdue only', 'On time or overdue');
    await choose(tester, 'All statuses', 'Completed');
    expect(
      fleet.maintenance.queries.last['status'],
      MaintenanceStatus.completed,
    );
    expect(find.text('Brakes'), findsOneWidget);
    expect(find.text('Oil change'), findsNothing);
  });

  testWidgets('search sends the text', (tester) async {
    await open(tester);

    await tester.enterText(
      find.widgetWithText(TextField, 'Search maintenance'),
      'gear',
    );
    await tester.pumpAndSettle(const Duration(seconds: 1));

    expect(fleet.maintenance.queries.last['query'], 'gear');
    expect(find.text('Gearbox'), findsOneWidget);
    expect(find.text('Oil change'), findsNothing);
  });

  testWidgets('an empty list invites scheduling the first job', (tester) async {
    fleet.maintenance.records.clear();
    await open(tester);

    expect(find.text('No maintenance records yet'), findsOneWidget);
  });

  testWidgets('load failure shows Try again', (tester) async {
    fleet.maintenance.listError = networkError;
    await open(tester);

    expect(find.text('Could not load maintenance'), findsOneWidget);
    fleet.maintenance.listError = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Oil change'), findsOneWidget);
  });

  group('add', () {
    testWidgets('schedules work with cost and odometer', (tester) async {
      await open(tester);

      await tapText(tester, 'Add maintenance');
      await choose(
        tester,
        'Select a vehicle',
        'AB 12345 · ${vehicles.vehicles[0].displayName}',
      );
      await fillField(tester, 'Description *', ' Replace tyres ');
      await pickToday(tester, 'Scheduled date *');
      await fillField(tester, 'Cost', '120,50');
      await fillField(tester, 'Odometer (km)', '45000');
      await tapText(tester, 'Add maintenance', last: true);

      final sent = fleet.maintenance.created.single;
      expect(sent.description, 'Replace tyres');
      expect(sent.cost, 120.5);
      expect(sent.odometerKm, 45000);
      expect(sent.status, MaintenanceStatus.scheduled);
      expect(sent.completedDate, isNull);
      expect(find.text('Maintenance for AB 12345 added'), findsOneWidget);
    });

    testWidgets('required fields are named', (tester) async {
      await open(tester);

      await tapText(tester, 'Add maintenance');
      await tapText(tester, 'Add maintenance', last: true);

      expect(find.text('Choose the vehicle.'), findsOneWidget);
      expect(find.text('Enter the description.'), findsOneWidget);
      expect(find.text('Choose the scheduled date.'), findsOneWidget);
      expect(fleet.maintenance.created, isEmpty);
    });

    testWidgets('cost and odometer are validated locally', (tester) async {
      await open(tester);

      await tapText(tester, 'Add maintenance');
      await fillField(tester, 'Cost', 'abc');
      expect(
        find.text('Enter the cost as a number, for example 120.50.'),
        findsOneWidget,
      );
      await fillField(tester, 'Cost', '-4');
      expect(find.text('The cost cannot be negative.'), findsOneWidget);
      await fillField(tester, 'Cost', '1.234');
      expect(
        find.text('Use at most 2 decimal places for the cost.'),
        findsOneWidget,
      );
      await fillField(tester, 'Odometer (km)', '12.5');
      expect(
        find.text('Enter the odometer reading as a whole number.'),
        findsOneWidget,
      );
    });

    testWidgets('the completion date only exists for completed work', (
      tester,
    ) async {
      await open(tester);

      await tapText(tester, 'Add maintenance');
      expect(find.text('Completion date'), findsNothing);

      await choose(tester, 'Scheduled', 'Completed');
      expect(find.text('Completion date'), findsOneWidget);
    });

    testWidgets(
      'a completion date picked earlier is not sent once the status changes back',
      (tester) async {
        await open(tester);

        await tapText(tester, 'Add maintenance');
        await choose(
          tester,
          'Select a vehicle',
          'AB 12345 · ${vehicles.vehicles[0].displayName}',
        );
        await fillField(tester, 'Description *', 'Tyres');
        await pickToday(tester, 'Scheduled date *');
        await choose(tester, 'Scheduled', 'Completed');
        await pickToday(tester, 'Completion date');
        await choose(tester, 'Completed', 'Scheduled');
        await tapText(tester, 'Add maintenance', last: true);

        expect(
          fleet.maintenance.created.single.status,
          MaintenanceStatus.scheduled,
        );
        expect(fleet.maintenance.created.single.completedDate, isNull);
      },
    );

    testWidgets('a completed job sends the chosen completion date', (
      tester,
    ) async {
      await open(tester);

      await tapText(tester, 'Add maintenance');
      await choose(
        tester,
        'Select a vehicle',
        'AB 12345 · ${vehicles.vehicles[0].displayName}',
      );
      await fillField(tester, 'Description *', 'Tyres');
      await pickToday(tester, 'Scheduled date *');
      await choose(tester, 'Scheduled', 'Completed');
      await pickToday(tester, 'Completion date');
      await tapText(tester, 'Add maintenance', last: true);

      expect(fleet.maintenance.created.single.completedDate, isNotNull);
    });

    testWidgets(
      'a refusal from the server (vehicle is driven) is shown in the dialog',
      (tester) async {
        fleet.maintenance.saveError = const ApiException(
          kind: ApiErrorKind.validation,
          statusCode: 422,
          message: 'AB 12345 is currently driven by Rahim Uddin. End the assignment before starting maintenance.',
        );
        await open(tester);

        await tapText(tester, 'Add maintenance');
        await choose(
          tester,
          'Select a vehicle',
          'AB 12345 · ${vehicles.vehicles[0].displayName}',
        );
        await fillField(tester, 'Description *', 'Gearbox');
        await pickToday(tester, 'Scheduled date *');
        await choose(tester, 'Scheduled', 'In progress');
        await tapText(tester, 'Add maintenance', last: true);

        expect(
          find.textContaining('End the assignment before starting maintenance'),
          findsOneWidget,
        );
        expect(find.text('Gearbox'), findsWidgets);
      },
    );
  });

  group('edit', () {
    testWidgets(
      'finished work cannot be reopened: only its own status is offered',
      (tester) async {
        await open(tester);

        await tapTooltip(tester, 'Edit Brakes');

        expect(find.text('Finished work cannot be reopened'), findsOneWidget);
        await tester.tap(find.text('Completed').last);
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(Overlay),
            matching: find.text('Scheduled'),
          ),
          findsNWidgets(1),
          reason: 'only the list pill behind the dialog, not a menu item',
        );
      },
    );

    testWidgets(
      'moving a job to In progress sends the new status and refreshes the vehicles',
      (tester) async {
        await open(tester);
        final before = vehicles.fetchCalls;

        await tapTooltip(tester, 'Edit Oil change');
        await choose(tester, 'Scheduled', 'In progress');
        await tapText(tester, 'Save changes');

        expect(
          fleet.maintenance.updated.single.status,
          MaintenanceStatus.inProgress,
        );
        expect(find.text('Maintenance for AB 12345 updated'), findsOneWidget);
        expect(
          vehicles.fetchCalls,
          greaterThan(before),
          reason: 'the vehicle status may have changed on the server',
        );
      },
    );
  });

  testWidgets('delete asks, removes, and refreshes the vehicles', (
    tester,
  ) async {
    await open(tester);
    final before = vehicles.fetchCalls;

    await tapTooltip(tester, 'Delete Gearbox');
    expect(
      find.textContaining('"Gearbox" for AB 12345 will be removed'),
      findsOneWidget,
    );
    await tapText(tester, 'Delete', last: true);

    expect(find.text('Maintenance record deleted'), findsOneWidget);
    expect(find.text('Gearbox'), findsNothing);
    expect(vehicles.fetchCalls, greaterThan(before));
  });

  testWidgets('fits phone, tablet and desktop', (tester) async {
    for (final size in const [
      Size(390, 844),
      Size(820, 1000),
      Size(1440, 900),
    ]) {
      await open(tester, size: size);
      expect(find.text('Oil change'), findsOneWidget);
      await tapText(tester, 'Add maintenance');
      await tapText(tester, 'Cancel');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
