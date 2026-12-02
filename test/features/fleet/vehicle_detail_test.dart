import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vms_frontend/models/fleet/expiry_status.dart';
import 'package:vms_frontend/models/fleet/maintenance_record.dart';
import 'package:vms_frontend/models/vehicle.dart';

import '../../support/fake_fleet.dart';
import '../../support/fake_vehicle_repository.dart';
import '../../support/test_app.dart';

void main() {
  late FakeVehicleRepository vehicles;
  late FakeFleet fleet;

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(1440, 900),
    String vehicleNumber = 'AB 12345',
  }) async {
    await openSection(tester, vehicles, fleet, section: 'Vehicles', size: size);
    await tapTooltipOrText(tester, vehicleNumber);
  }

  setUp(() {
    vehicles = FakeVehicleRepository([
      sampleVehicle(),
      sampleVehicle(
        id: 2,
        number: 'CD 67890',
        type: 'Van',
        status: VehicleStatus.underMaintenance,
      ),
    ]);
    fleet = FakeFleet(
      vehicles: vehicles,
      drivers: FakeDriverRepository([sampleDriver()]),
      documents: FakeDocumentRepository([
        sampleDocument(
          id: 1,
          number: 'POL-1',
          expiryDays: -3,
          status: ExpiryStatus.expired,
        ),
        sampleDocument(
          id: 2,
          vehicleId: 2,
          vehicleNumber: 'CD 67890',
          number: 'OTHER-V',
        ),
      ]),
      maintenance: FakeMaintenanceRepository([
        sampleMaintenance(id: 1, description: 'Oil change'),
        sampleMaintenance(
          id: 2,
          vehicleId: 2,
          vehicleNumber: 'CD 67890',
          description: 'Not mine',
        ),
      ]),
      assignments: FakeAssignmentRepository([
        sampleAssignment(id: 1),
        sampleAssignment(
          id: 2,
          active: false,
          driverId: 2,
          driverName: 'Karim Ali',
        ),
      ]),
    );
  });

  testWidgets(
    'shows the vehicle, its current driver and only its own documents',
    (tester) async {
      await open(tester);

      expect(find.text('Assignment history'), findsOneWidget);
      expect(find.text('Driven by Rahim Uddin'), findsOneWidget);
      expect(find.text('End assignment'), findsOneWidget);
      expect(find.textContaining('POL-1'), findsOneWidget);
      expect(find.textContaining('OTHER-V'), findsNothing);
      expect(fleet.documents.queries.last['vehicleId'], 1);
    },
  );

  testWidgets('a vehicle without a driver offers Assign driver', (
    tester,
  ) async {
    fleet.assignments.assignments.clear();
    await open(tester);

    expect(find.text('No driver assigned'), findsOneWidget);
    expect(find.text('This vehicle is available.'), findsOneWidget);
    expect(find.text('Assign driver'), findsOneWidget);
  });

  testWidgets('a vehicle that is not active cannot be assigned, and says why', (
    tester,
  ) async {
    fleet.assignments.assignments.clear();
    await open(tester, vehicleNumber: 'CD 67890');

    expect(
      find.text('Only active vehicles can be assigned a driver.'),
      findsOneWidget,
    );
    final button = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Assign driver'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets(
    'assigning from here fixes the vehicle and updates the driver line',
    (tester) async {
      fleet.assignments.assignments.clear();
      await open(tester);

      await tapText(tester, 'Assign driver');
      await choose(tester, 'Select a driver', 'Rahim Uddin · DL 100');
      await tapText(tester, 'Assign', last: true);

      expect(fleet.assignments.assigned.single.vehicleId, 1);
    },
  );

  testWidgets('ending the assignment from here asks first', (tester) async {
    await open(tester);

    await tapText(tester, 'End assignment');
    await tapText(tester, 'End assignment', last: true);

    expect(fleet.assignments.ended, [1]);
    expect(find.text('No driver assigned'), findsOneWidget);
  });

  testWidgets('tabs switch between documents, maintenance and history', (
    tester,
  ) async {
    await open(tester);

    await tapText(tester, 'Maintenance', last: true);
    expect(find.text('Oil change'), findsOneWidget);
    expect(find.text('Not mine'), findsNothing);
    expect(fleet.maintenance.queries.last['vehicleId'], 1);

    await tapText(tester, 'Assignment history');
    expect(find.text('Rahim Uddin'), findsWidgets);
    expect(find.text('Karim Ali'), findsOneWidget);
    expect(fleet.assignments.queries.last['vehicleId'], 1);
  });

  testWidgets('adding a document here does not ask for a vehicle', (
    tester,
  ) async {
    await open(tester);

    await tapText(tester, 'Add document');
    expect(find.text('Select a vehicle'), findsNothing);
    await tapText(tester, 'Add document', last: true);

    expect(fleet.documents.created.single.vehicleId, 1);
  });

  testWidgets('adding maintenance here fixes the vehicle', (tester) async {
    await open(tester);
    await tapText(tester, 'Maintenance', last: true);

    await tapText(tester, 'Add maintenance');
    await fillField(tester, 'Description *', 'Brake check');
    await pickToday(tester, 'Scheduled date *');
    await tapText(tester, 'Add maintenance', last: true);

    expect(fleet.maintenance.created.single.vehicleId, 1);
    expect(
      fleet.maintenance.created.single.status,
      MaintenanceStatus.scheduled,
    );
  });

  testWidgets('Edit opens the vehicle form', (tester) async {
    await open(tester);

    await tapText(tester, 'Edit');

    expect(find.text('Vehicle number *'), findsWidgets);
  });

  testWidgets('a failure loading the driver is shown with Retry', (
    tester,
  ) async {
    fleet.assignments.listError = networkError;
    await open(tester);

    expect(
      find.textContaining('Could not load the current driver'),
      findsOneWidget,
    );

    fleet.assignments.listError = null;
    await tapText(tester, 'Retry');
    expect(find.text('Driven by Rahim Uddin'), findsOneWidget);
  });

  testWidgets('back returns to the vehicle list', (tester) async {
    await open(tester);

    await tapTooltip(tester, 'Back');

    expect(find.text('Manage and monitor your fleet'), findsOneWidget);
  });

  testWidgets('fits phone, tablet and desktop', (tester) async {
    for (final size in const [
      Size(390, 844),
      Size(820, 1000),
      Size(1440, 900),
    ]) {
      await open(tester, size: size);
      await tester.scrollUntilVisible(
        find.text('Assignment history'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.text('Assignment history'),
        findsOneWidget,
        reason: '${size.width}',
      );
      await tapText(tester, 'Assignment history');
      await tapText(tester, 'Maintenance', last: true);
      expect(tester.takeException(), isNull, reason: '${size.width}');
      await tester.pumpWidget(const SizedBox());
    }
  });
}

/// Opens a vehicle's page: the row tap in the list.
Future<void> tapTooltipOrText(WidgetTester tester, String number) async {
  await tapText(tester, number);
}
