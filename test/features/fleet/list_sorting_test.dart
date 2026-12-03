import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
      drivers: FakeDriverRepository([sampleDriver()]),
      documents: FakeDocumentRepository([sampleDocument()]),
      maintenance: FakeMaintenanceRepository([sampleMaintenance()]),
      assignments: FakeAssignmentRepository([sampleAssignment()]),
    );
  });

  Future<void> open(
    WidgetTester tester,
    String section, {
    Size size = const Size(1440, 900),
  }) => openSection(tester, vehicles, fleet, section: section, size: size);

  testWidgets('drivers: default sort, then each choice goes to the server', (
    tester,
  ) async {
    await open(tester, 'Drivers');
    expect(fleet.drivers.queries.last['sort'], 'fullName,asc,ignorecase');

    await choose(tester, 'Name A–Z', 'Licence expires soonest');
    expect(fleet.drivers.queries.last['sort'], 'licenseExpiryDate,asc');
    expect(fleet.drivers.queries.last['page'], 0);

    await choose(tester, 'Licence expires soonest', 'Name Z–A');
    expect(fleet.drivers.queries.last['sort'], 'fullName,desc,ignorecase');
  });

  testWidgets(
    'documents: soonest expiry first, and by vehicle number or type',
    (tester) async {
      await open(tester, 'Documents');
      expect(fleet.documents.queries.last['sort'], 'expiryDate,asc');

      await choose(tester, 'Expires soonest', 'Vehicle number');
      expect(fleet.documents.queries.last['sort'], 'vehicle.vehicleNumber,asc');

      await choose(tester, 'Vehicle number', 'Expires latest');
      expect(fleet.documents.queries.last['sort'], 'expiryDate,desc');
    },
  );

  testWidgets('maintenance: newest first, and by cost either way', (
    tester,
  ) async {
    await open(tester, 'Maintenance');
    expect(fleet.maintenance.queries.last['sort'], 'scheduledDate,desc');

    await choose(tester, 'Newest date first', 'Cost, high to low');
    expect(fleet.maintenance.queries.last['sort'], 'cost,desc');

    await choose(tester, 'Cost, high to low', 'Cost, low to high');
    expect(fleet.maintenance.queries.last['sort'], 'cost,asc');
  });

  testWidgets('assignments: newest first, and by driver', (tester) async {
    await open(tester, 'Assignments');
    expect(fleet.assignments.queries.last['sort'], 'assignedAt,desc');

    await choose(tester, 'Newest first', 'Driver A–Z');
    expect(fleet.assignments.queries.last['sort'], 'driver.fullName,asc');
  });

  testWidgets('sorting is kept while filters change', (tester) async {
    await open(tester, 'Maintenance');
    await choose(tester, 'Newest date first', 'Cost, low to high');

    await choose(tester, 'All statuses', 'Completed');

    expect(fleet.maintenance.queries.last['sort'], 'cost,asc');
    expect(fleet.maintenance.queries.last['status'] != null, isTrue);
  });

  testWidgets('the sort control fits on phone, tablet and desktop', (
    tester,
  ) async {
    for (final section in [
      'Drivers',
      'Documents',
      'Maintenance',
      'Assignments',
    ]) {
      for (final size in const [
        Size(390, 844),
        Size(820, 1000),
        Size(1440, 900),
      ]) {
        await open(tester, section, size: size);
        expect(
          find.text('Sort by'),
          findsOneWidget,
          reason: '$section ${size.width}',
        );
        expect(
          tester.takeException(),
          isNull,
          reason: '$section ${size.width}',
        );
        await tester.pumpWidget(const SizedBox());
      }
    }
  });
}
