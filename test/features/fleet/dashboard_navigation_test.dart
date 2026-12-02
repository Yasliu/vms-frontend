import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vms_frontend/features/fleet/widgets/fleet_widgets.dart';
import 'package:vms_frontend/models/fleet/expiry_item.dart';
import 'package:vms_frontend/models/fleet/expiry_status.dart';

import '../../support/fake_fleet.dart';
import '../../support/fake_vehicle_repository.dart';
import '../../support/test_app.dart';

void main() {
  late FakeVehicleRepository vehicles;
  late FakeFleet fleet;

  setUp(() {
    vehicles = FakeVehicleRepository([sampleVehicle()]);
    fleet = FakeFleet(vehicles: vehicles);
  });

  group('dashboard', () {
    testWidgets('is where the app lands and shows the key figures', (
      tester,
    ) async {
      await openSection(tester, vehicles, fleet);

      expect(find.text('Dashboard'), findsWidgets);
      expect(find.text('Fleet overview'), findsOneWidget);
      expect(find.text('Total vehicles'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('Expired documents'), findsOneWidget);
      expect(find.text('Overdue maintenance'), findsOneWidget);
      expect(find.text('1234.50'), findsOneWidget);
      expect(find.text('Most urgent expiries'), findsOneWidget);
      expect(find.text('Insurance'), findsOneWidget);
      expect(find.text('Replace brake pads'), findsOneWidget);
      expect(find.text('Truck'), findsOneWidget);
    });

    testWidgets('every card shows its own figure', (tester) async {
      await openSection(tester, vehicles, fleet);

      String valueOf(String label) => tester
          .widget<StatCard>(
            find.byWidgetPredicate((w) => w is StatCard && w.label == label),
          )
          .value;

      expect(valueOf('Total vehicles'), '12');
      expect(valueOf('Vehicles available'), '3');
      expect(valueOf('Vehicles in use'), '6');
      expect(valueOf('Active drivers'), '7');
      expect(valueOf('Expired documents'), '2');
      expect(valueOf('Documents expiring soon'), '3');
      expect(valueOf('Expired licences'), '1');
      expect(valueOf('Licences expiring soon'), '4');
      expect(valueOf('Overdue maintenance'), '5');
      expect(valueOf('Maintenance in progress'), '2');
      expect(valueOf('Jobs completed'), '11');
      expect(valueOf('Maintenance cost'), '1234.50');
    });

    testWidgets('shows a loading state, then the content', (tester) async {
      final gate = Completer<void>();
      fleet.dashboard.gate = gate;
      await openApp(tester, vehicles, fleet: fleet);
      await typeCredentials(tester);
      await tester.tap(find.text('Sign in'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.text('Loading dashboard…'), findsWidgets);
      expect(find.text('Total vehicles'), findsNothing);

      gate.complete();
      await tester.pumpAndSettle();

      expect(find.text('Total vehicles'), findsOneWidget);
    });

    testWidgets('a failed load shows the error and Try again recovers', (
      tester,
    ) async {
      fleet.dashboard.error = networkError;
      await openSection(tester, vehicles, fleet);

      expect(find.text('Could not load the dashboard'), findsOneWidget);
      expect(find.textContaining('Cannot reach the server'), findsOneWidget);

      fleet.dashboard.error = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expect(find.text('Total vehicles'), findsOneWidget);
      expect(find.text('Could not load the dashboard'), findsNothing);
    });

    testWidgets('a failed refresh keeps the figures and warns', (tester) async {
      await openSection(tester, vehicles, fleet);

      fleet.dashboard.error = networkError;
      await tester.tap(find.byTooltip('Refresh dashboard'));
      await tester.pumpAndSettle();

      expect(find.text('Total vehicles'), findsOneWidget);
      expect(find.textContaining('Could not refresh'), findsOneWidget);
    });

    testWidgets('an empty fleet shows calm zeroes and empty panels', (
      tester,
    ) async {
      fleet.dashboard.dashboard_ = sampleDashboard(
        expiredDocs: 0,
        soonDocs: 0,
        expiredLicences: 0,
        soonLicences: 0,
        overdue: 0,
        expiries: [],
        upcoming: [],
      );
      await openSection(tester, vehicles, fleet);

      expect(
        find.text('No documents or licences are expired or expiring soon.'),
        findsOneWidget,
      );
      expect(find.text('No maintenance is scheduled.'), findsOneWidget);
    });

    testWidgets('tapping an attention card opens the list already filtered', (
      tester,
    ) async {
      fleet.documents.documents.add(
        sampleDocument(status: ExpiryStatus.expired),
      );
      await openSection(tester, vehicles, fleet);

      await tapText(tester, 'Expired documents');

      expect(
        find.text('Registration, insurance and other vehicle documents'),
        findsOneWidget,
      );
      expect(
        fleet.documents.queries.last['expiryStatus']?.toString(),
        'ExpiryStatus.expired',
      );
    });

    testWidgets('tapping Overdue maintenance filters to overdue only', (
      tester,
    ) async {
      await openSection(tester, vehicles, fleet);

      await tapText(tester, 'Overdue maintenance');

      expect(fleet.maintenance.queries.last['overdue'], isTrue);
    });

    testWidgets('tapping an expired licence card filters drivers', (
      tester,
    ) async {
      await openSection(tester, vehicles, fleet);

      await tapText(tester, 'Expired licences');

      expect(
        fleet.drivers.queries.last['licenseStatus']?.toString(),
        'ExpiryStatus.expired',
      );
    });

    testWidgets('tapping a licence expiry row opens that driver', (
      tester,
    ) async {
      fleet.dashboard.dashboard_ = sampleDashboard(
        expiries: [
          sampleExpiry(
            kind: ExpiryKind.driverLicense,
            title: 'Driving licence DL 200',
            subject: 'Karim Ali',
            subjectId: 2,
          ),
        ],
      );
      await openSection(tester, vehicles, fleet);

      await tapText(tester, 'Driving licence DL 200');

      expect(fleet.drivers.queries.last['query'], 'Karim Ali');
    });

    testWidgets('tapping a document expiry row opens the vehicle page', (
      tester,
    ) async {
      await openSection(tester, vehicles, fleet);

      await tapText(tester, 'Insurance');

      expect(find.text('Assignment history'), findsOneWidget);
      expect(find.text('AB 12345'), findsWidgets);
    });
  });

  group('navigation', () {
    testWidgets('every sidebar entry opens its screen (desktop)', (
      tester,
    ) async {
      await openSection(tester, vehicles, fleet);

      final expectations = {
        'Vehicles': 'Manage and monitor your fleet',
        'Drivers': 'Manage drivers and their licences',
        'Assignments': 'Which driver is driving which vehicle',
        'Maintenance': 'Services, repairs and inspections across the fleet',
        'Documents': 'Registration, insurance and other vehicle documents',
        'Expiries': 'Expiry tracking',
        'Dashboard': 'Fleet overview and what needs your attention',
      };
      for (final entry in expectations.entries) {
        await goTo(tester, entry.key);
        expect(
          find.textContaining(entry.value),
          findsWidgets,
          reason: entry.key,
        );
      }
    });

    testWidgets('sidebar works on a tablet rail and a phone drawer', (
      tester,
    ) async {
      for (final size in const [Size(820, 1000), Size(390, 844)]) {
        await openSection(tester, vehicles, fleet, size: size);
        for (final section in [
          'Drivers',
          'Documents',
          'Maintenance',
          'Assignments',
          'Expiries',
        ]) {
          await goTo(tester, section);
          expect(
            tester.takeException(),
            isNull,
            reason: '$section at ${size.width}',
          );
        }
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('Register vehicle opens the form on top of the vehicle list', (
      tester,
    ) async {
      await openSection(tester, vehicles, fleet);

      await goTo(tester, 'Register vehicle');
      expect(find.text('Vehicle number *'), findsWidgets);

      await tester.tap(find.byTooltip('Back to vehicles'));
      await tester.pumpAndSettle();
      expect(find.text('Manage and monitor your fleet'), findsOneWidget);
    });

    testWidgets(
      'the sidebar highlights the vehicle section on a vehicle page',
      (tester) async {
        await openSection(tester, vehicles, fleet, section: 'Vehicles');

        await tapText(tester, 'Details');

        expect(find.text('Assignment history'), findsOneWidget);
        expect(find.byIcon(Icons.directions_car_outlined), findsWidgets);
      },
    );
  });
}
