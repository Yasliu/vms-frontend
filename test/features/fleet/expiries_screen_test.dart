import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vms_frontend/models/fleet/expiry_item.dart';
import 'package:vms_frontend/models/fleet/expiry_status.dart';

import '../../support/fake_fleet.dart';
import '../../support/fake_vehicle_repository.dart';
import '../../support/test_app.dart';

void main() {
  late FakeVehicleRepository vehicles;
  late FakeFleet fleet;

  Future<void> open(WidgetTester tester, {Size size = const Size(1440, 900)}) =>
      openSection(tester, vehicles, fleet, section: 'Expiries', size: size);

  setUp(() {
    vehicles = FakeVehicleRepository([sampleVehicle()]);
    fleet = FakeFleet(
      vehicles: vehicles,
      dashboard: FakeDashboardRepository(
        expiries: [
          sampleExpiry(),
          sampleExpiry(
            kind: ExpiryKind.driverLicense,
            id: 2,
            title: 'Driving licence DL 200',
            subject: 'Karim Ali',
            subjectId: 2,
            days: 12,
            status: ExpiryStatus.expiringSoon,
          ),
        ],
      ),
    );
  });

  testWidgets('lists documents and licences with how long is left', (
    tester,
  ) async {
    await open(tester);

    expect(find.text('Expiry tracking'), findsOneWidget);
    expect(find.text('Insurance'), findsOneWidget);
    expect(find.text('Driving licence DL 200'), findsOneWidget);
    expect(find.text('Expired 3 days ago'), findsOneWidget);
    expect(find.text('Expires in 12 days'), findsOneWidget);
    expect(find.textContaining('2 items'), findsOneWidget);
    expect(fleet.dashboard.expiryQueries.last.days, 30);
  });

  testWidgets('status chips narrow the list through the server', (
    tester,
  ) async {
    await open(tester);

    await tapText(tester, 'Expired');

    expect(fleet.dashboard.expiryQueries.last.status, ExpiryStatus.expired);
    expect(find.text('Insurance'), findsOneWidget);
    expect(find.text('Driving licence DL 200'), findsNothing);

    await tapText(tester, 'All');
    expect(fleet.dashboard.expiryQueries.last.status, isNull);
    expect(find.text('Driving licence DL 200'), findsOneWidget);
  });

  testWidgets('the look-ahead window is sent', (tester) async {
    await open(tester);

    await choose(tester, 'Next 30 days', 'Next 90 days');

    expect(fleet.dashboard.expiryQueries.last.days, 90);
  });

  testWidgets('nothing to show is a good-news empty state', (tester) async {
    fleet.dashboard.expiryItems = [];
    await open(tester);

    expect(find.text('Nothing needs attention'), findsOneWidget);
    expect(find.textContaining('next 30 days'), findsOneWidget);
  });

  testWidgets('failure, retry, and refresh', (tester) async {
    fleet.dashboard.error = networkError;
    await open(tester);
    expect(find.text('Could not load expiries'), findsOneWidget);

    fleet.dashboard.error = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Insurance'), findsOneWidget);

    final calls = fleet.dashboard.expiryQueries.length;
    await tapTooltip(tester, 'Refresh expiries');
    expect(fleet.dashboard.expiryQueries.length, calls + 1);
  });

  testWidgets(
    'opening a licence goes to that driver; a document to its vehicle',
    (tester) async {
      await open(tester);

      await tapText(tester, 'Driving licence DL 200');
      expect(fleet.drivers.queries.last['query'], 'Karim Ali');

      await goTo(tester, 'Expiries');
      await tapText(tester, 'Insurance');
      expect(find.text('Assignment history'), findsOneWidget);
    },
  );

  testWidgets('fits phone, tablet and desktop', (tester) async {
    for (final size in const [
      Size(390, 844),
      Size(820, 1000),
      Size(1440, 900),
    ]) {
      await open(tester, size: size);
      expect(find.text('Insurance'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
