import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vms_frontend/core/network/api_exception.dart';
import 'package:vms_frontend/models/fleet/expiry_status.dart';

import '../../support/fake_fleet.dart';
import '../../support/fake_vehicle_repository.dart';
import '../../support/test_app.dart';

void main() {
  late FakeVehicleRepository vehicles;
  late FakeFleet fleet;

  setUp(() {
    vehicles = FakeVehicleRepository([sampleVehicle()]);
    fleet = FakeFleet(
      vehicles: vehicles,
      drivers: FakeDriverRepository([
        sampleDriver(id: 1, vehicleId: 1, vehicleNumber: 'AB 12345'),
        sampleDriver(id: 2, name: 'Karim Ali', license: 'DL 200'),
        sampleDriver(id: 3, name: 'Nadia Islam', license: 'DL 300'),
        sampleDriver(
          id: 4,
          name: 'Expired Ed',
          license: 'DL 400',
          licenseDays: -3,
          licenseStatus: ExpiryStatus.expired,
        ),
      ]),
      assignments: FakeAssignmentRepository([sampleAssignment(id: 1)]),
    );
  });

  Future<void> openAssignments(
    WidgetTester tester, {
    Size size = const Size(1440, 900),
  }) =>
      openSection(tester, vehicles, fleet, section: 'Assignments', size: size);

  Future<void> openVehicle(
    WidgetTester tester, {
    Size size = const Size(1440, 900),
  }) async {
    await openSection(tester, vehicles, fleet, section: 'Vehicles', size: size);
    await tapText(tester, 'AB 12345');
  }

  group('from the assignments list', () {
    testWidgets('only active assignments offer Change driver', (tester) async {
      fleet.assignments.assignments.add(
        sampleAssignment(
          id: 2,
          driverId: 2,
          driverName: 'Karim Ali',
          active: false,
        ),
      );
      await openAssignments(tester);

      expect(find.text('Change driver'), findsOneWidget);
    });

    testWidgets(
      'the dialog names the vehicle and the current driver and offers only free drivers',
      (tester) async {
        await openAssignments(tester);

        await tapText(tester, 'Change driver');

        expect(
          find.text('AB 12345 · currently driven by Rahim Uddin'),
          findsOneWidget,
        );
        expect(
          find.text('The current driver stops driving it'),
          findsOneWidget,
        );
        await tester.tap(
          find.text('Select the new driver'),
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();
        expect(find.text('Karim Ali · DL 200'), findsOneWidget);
        expect(find.text('Nadia Islam · DL 300'), findsOneWidget);
        expect(
          find.text('Rahim Uddin · DL 100'),
          findsNothing,
          reason: 'he already drives it',
        );
        expect(
          find.text('Expired Ed · DL 400'),
          findsNothing,
          reason: 'an expired licence cannot be assigned',
        );
      },
    );

    testWidgets('choosing a new driver changes it in one request', (
      tester,
    ) async {
      await openAssignments(tester);

      await tapText(tester, 'Change driver');
      await choose(tester, 'Select the new driver', 'Karim Ali · DL 200');
      await tapText(tester, 'Change driver', last: true);

      final sent = fleet.assignments.changed.single;
      expect(sent.vehicleId, 1);
      expect(sent.driverId, 2);
      expect(
        fleet.assignments.ended,
        isEmpty,
        reason: 'ending and assigning is one server operation',
      );
      expect(fleet.assignments.assigned, isEmpty);
      expect(find.textContaining('now drives AB 12345'), findsOneWidget);
      expect(
        find.text('Ended'),
        findsOneWidget,
        reason: 'the old assignment is in the history',
      );
      expect(find.text('Active'), findsOneWidget);
    });

    testWidgets('a driver must be chosen', (tester) async {
      await openAssignments(tester);

      await tapText(tester, 'Change driver');
      await tapText(tester, 'Change driver', last: true);

      expect(find.text('Choose a driver.'), findsOneWidget);
      expect(fleet.assignments.changed, isEmpty);
    });

    testWidgets('a refusal is shown in the dialog and nothing changes', (
      tester,
    ) async {
      fleet.assignments.saveError = const ApiException(
        kind: ApiErrorKind.validation,
        statusCode: 422,
        message: 'Karim Ali is already driving CD 67890.',
      );
      await openAssignments(tester);

      await tapText(tester, 'Change driver');
      await choose(tester, 'Select the new driver', 'Karim Ali · DL 200');
      await tapText(tester, 'Change driver', last: true);

      expect(
        find.text('Karim Ali is already driving CD 67890.'),
        findsOneWidget,
      );
      expect(
        find.text('New driver *'),
        findsOneWidget,
        reason: 'the dialog stays open',
      );
      expect(find.text('Active'), findsOneWidget);
    });

    testWidgets('cancelling changes nothing', (tester) async {
      await openAssignments(tester);

      await tapText(tester, 'Change driver');
      await tapText(tester, 'Cancel');

      expect(fleet.assignments.changed, isEmpty);
    });

    testWidgets('with no free driver the dialog explains and cannot submit', (
      tester,
    ) async {
      fleet.drivers.availableOverride = [];
      await openAssignments(tester);

      await tapText(tester, 'Change driver');

      expect(
        find.textContaining('There are no available drivers'),
        findsOneWidget,
      );
      final button = tester.widget<FilledButton>(
        find.ancestor(
          of: find.text('Change driver').last,
          matching: find.byType(FilledButton),
        ),
      );
      expect(button.onPressed, isNull);
    });
  });

  group('from the vehicle page', () {
    testWidgets('a driven vehicle offers Change driver and End assignment', (
      tester,
    ) async {
      await openVehicle(tester);

      expect(find.text('Driven by Rahim Uddin'), findsOneWidget);
      expect(find.text('Change driver'), findsOneWidget);
      expect(find.text('End assignment'), findsOneWidget);
    });

    testWidgets('changing the driver updates the line on the page', (
      tester,
    ) async {
      await openVehicle(tester);

      await tapText(tester, 'Change driver');
      await choose(tester, 'Select the new driver', 'Nadia Islam · DL 300');
      await tapText(tester, 'Change driver', last: true);

      expect(fleet.assignments.changed.single.driverId, 3);
      expect(find.text('Driven by Driver 3'), findsOneWidget);
      expect(find.textContaining('now drives AB 12345'), findsOneWidget);
    });

    testWidgets('a vehicle without a driver offers Assign, not Change', (
      tester,
    ) async {
      fleet.assignments.assignments.clear();
      await openVehicle(tester);

      expect(find.text('Assign driver'), findsOneWidget);
      expect(find.text('Change driver'), findsNothing);
    });

    testWidgets('both buttons fit on a phone', (tester) async {
      await openVehicle(tester, size: const Size(390, 844));

      expect(find.text('Change driver'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
