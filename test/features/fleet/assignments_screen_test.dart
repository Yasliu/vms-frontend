import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vms_frontend/core/network/api_exception.dart';

import '../../support/fake_fleet.dart';
import '../../support/fake_vehicle_repository.dart';
import '../../support/test_app.dart';

void main() {
  late FakeVehicleRepository vehicles;
  late FakeFleet fleet;

  Future<void> open(WidgetTester tester, {Size size = const Size(1440, 900)}) =>
      openSection(tester, vehicles, fleet, section: 'Assignments', size: size);

  setUp(() {
    vehicles = FakeVehicleRepository([
      sampleVehicle(),
      sampleVehicle(id: 2, number: 'CD 67890', type: 'Van'),
    ]);
    fleet = FakeFleet(
      vehicles: vehicles,
      drivers: FakeDriverRepository([
        sampleDriver(id: 1),
        sampleDriver(id: 2, name: 'Karim Ali', license: 'DL 200'),
      ]),
      assignments: FakeAssignmentRepository([
        sampleAssignment(id: 1),
        sampleAssignment(
          id: 2,
          vehicleId: 2,
          vehicleNumber: 'CD 67890',
          driverId: 2,
          driverName: 'Karim Ali',
          active: false,
        ),
      ]),
    );
  });

  testWidgets('shows active and ended assignments', (tester) async {
    await open(tester);

    expect(find.text('AB 12345 · Rahim Uddin'), findsOneWidget);
    expect(find.text('CD 67890 · Karim Ali'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Ended'), findsOneWidget);
    expect(
      find.text('End assignment'),
      findsOneWidget,
      reason: 'only an active one can be ended',
    );
  });

  testWidgets('filter by state and search', (tester) async {
    await open(tester);

    await choose(tester, 'Active and ended', 'Ended');
    expect(fleet.assignments.queries.last['active'], isFalse);
    expect(find.text('CD 67890 · Karim Ali'), findsOneWidget);
    expect(find.text('AB 12345 · Rahim Uddin'), findsNothing);

    await choose(tester, 'Ended', 'Active and ended');
    await tester.enterText(
      find.widgetWithText(TextField, 'Search assignments'),
      'rahim',
    );
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(fleet.assignments.queries.last['query'], 'rahim');
    expect(find.text('CD 67890 · Karim Ali'), findsNothing);
  });

  testWidgets('empty list and load failure', (tester) async {
    fleet.assignments.listError = networkError;
    await open(tester);
    expect(find.text('Could not load assignments'), findsOneWidget);

    fleet.assignments
      ..listError = null
      ..assignments.clear();
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('No assignments yet'), findsOneWidget);
  });

  group('assign', () {
    testWidgets('only available vehicles and drivers are offered', (
      tester,
    ) async {
      vehicles.availableOverride = [vehicles.vehicles[1]];
      fleet.drivers.availableOverride = [fleet.drivers.drivers[1]];
      await open(tester);

      await tapText(tester, 'Assign driver');
      await tester.tap(find.text('Select a vehicle'), warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(
        find.text('AB 12345 · ${vehicles.vehicles[0].displayName}'),
        findsNothing,
      );
      expect(
        find.text('CD 67890 · ${vehicles.vehicles[1].displayName}'),
        findsOneWidget,
      );
    });

    testWidgets('assigning sends the choice and confirms', (tester) async {
      await open(tester);

      await tapText(tester, 'Assign driver');
      await choose(
        tester,
        'Select a vehicle',
        'CD 67890 · ${vehicles.vehicles[1].displayName}',
      );
      await choose(tester, 'Select a driver', 'Karim Ali · DL 200');
      await tapText(tester, 'Assign', last: true);

      final sent = fleet.assignments.assigned.single;
      expect(sent.vehicleId, 2);
      expect(sent.driverId, 2);
      expect(sent.notes, isNull);
      expect(find.textContaining('assigned to'), findsOneWidget);
    });

    testWidgets('both choices are required', (tester) async {
      await open(tester);

      await tapText(tester, 'Assign driver');
      await tapText(tester, 'Assign', last: true);

      expect(find.text('Choose a vehicle.'), findsOneWidget);
      expect(find.text('Choose a driver.'), findsOneWidget);
      expect(fleet.assignments.assigned, isEmpty);
    });

    testWidgets(
      'when nobody is available the dialog explains why and cannot submit',
      (tester) async {
        vehicles.availableOverride = [];
        await open(tester);

        await tapText(tester, 'Assign driver');

        expect(
          find.textContaining('There are no available vehicles'),
          findsOneWidget,
        );
        expect(find.text('No available vehicles'), findsOneWidget);
        final assign = tester.widget<FilledButton>(
          find.ancestor(
            of: find.text('Assign').last,
            matching: find.byType(FilledButton),
          ),
        );
        expect(assign.onPressed, isNull, reason: 'nothing to submit');
      },
    );

    testWidgets(
      'a rule failure from the server is shown in the dialog, which stays open',
      (tester) async {
        fleet.assignments.saveError = const ApiException(
          kind: ApiErrorKind.validation,
          statusCode: 422,
          message: 'AB 12345 is already assigned to Rahim Uddin.',
        );
        await open(tester);

        await tapText(tester, 'Assign driver');
        await choose(
          tester,
          'Select a vehicle',
          'CD 67890 · ${vehicles.vehicles[1].displayName}',
        );
        await choose(tester, 'Select a driver', 'Karim Ali · DL 200');
        await tapText(tester, 'Assign', last: true);

        expect(
          find.text('AB 12345 is already assigned to Rahim Uddin.'),
          findsOneWidget,
        );
        expect(find.text('Assign driver'), findsWidgets);
      },
    );

    testWidgets('a failed load of the choices offers Try again', (
      tester,
    ) async {
      await open(tester);
      fleet.drivers.listError = networkError;

      await tapText(tester, 'Assign driver');
      expect(
        find.textContaining(
          'Could not load the available vehicles and drivers',
        ),
        findsOneWidget,
      );

      fleet.drivers.listError = null;
      await tapText(tester, 'Try again');
      expect(find.text('Select a driver'), findsOneWidget);
    });
  });

  group('end', () {
    testWidgets('asks first and then ends the assignment', (tester) async {
      await open(tester);

      await tapText(tester, 'End assignment');
      expect(find.text('End this assignment?'), findsOneWidget);
      expect(find.textContaining('stays in the history'), findsOneWidget);
      await tapText(tester, 'End assignment', last: true);

      expect(fleet.assignments.ended, [1]);
      expect(
        find.textContaining('is no longer driving AB 12345'),
        findsOneWidget,
      );
      expect(find.text('End assignment'), findsNothing);
    });

    testWidgets('cancelling changes nothing', (tester) async {
      await open(tester);

      await tapText(tester, 'End assignment');
      await tapText(tester, 'Cancel');

      expect(fleet.assignments.ended, isEmpty);
    });

    testWidgets('a failure is reported and the list is refreshed', (
      tester,
    ) async {
      fleet.assignments.saveError = const ApiException(
        kind: ApiErrorKind.validation,
        statusCode: 422,
        message: 'This assignment has already ended.',
      );
      await open(tester);
      final before = fleet.assignments.queries.length;

      await tapText(tester, 'End assignment');
      await tapText(tester, 'End assignment', last: true);

      expect(
        find.textContaining('This assignment has already ended.'),
        findsOneWidget,
      );
      expect(fleet.assignments.queries.length, greaterThan(before));
    });
  });

  testWidgets('fits phone, tablet and desktop', (tester) async {
    for (final size in const [
      Size(390, 844),
      Size(820, 1000),
      Size(1440, 900),
    ]) {
      await open(tester, size: size);
      expect(find.text('AB 12345 · Rahim Uddin'), findsOneWidget);
      await tapText(tester, 'Assign driver');
      await tapText(tester, 'Cancel');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
