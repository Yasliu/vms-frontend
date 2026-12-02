import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vms_frontend/core/network/api_exception.dart';
import 'package:vms_frontend/models/fleet/driver.dart';
import 'package:vms_frontend/models/fleet/expiry_status.dart';

import '../../support/fake_fleet.dart';
import '../../support/fake_vehicle_repository.dart';
import '../../support/test_app.dart';

void main() {
  late FakeVehicleRepository vehicles;
  late FakeFleet fleet;

  Future<void> open(WidgetTester tester, {Size size = const Size(1440, 900)}) =>
      openSection(tester, vehicles, fleet, section: 'Drivers', size: size);

  setUp(() {
    vehicles = FakeVehicleRepository([sampleVehicle()]);
    fleet = FakeFleet(
      vehicles: vehicles,
      drivers: FakeDriverRepository([
        sampleDriver(),
        sampleDriver(
          id: 2,
          name: 'Karim Ali',
          license: 'DL 200',
          licenseDays: 12,
          licenseStatus: ExpiryStatus.expiringSoon,
          vehicleId: 1,
          vehicleNumber: 'AB 12345',
        ),
        sampleDriver(
          id: 3,
          name: 'Expired Ed',
          license: 'DL 300',
          licenseDays: -4,
          licenseStatus: ExpiryStatus.expired,
          status: DriverStatus.onLeave,
        ),
      ]),
    );
  });

  testWidgets('lists drivers with status, licence state and current vehicle', (
    tester,
  ) async {
    await open(tester);

    expect(find.text('Rahim Uddin'), findsOneWidget);
    expect(find.text('Karim Ali'), findsOneWidget);
    expect(find.text('Expires in 12 days'), findsOneWidget);
    expect(find.text('Expired 4 days ago'), findsOneWidget);
    expect(find.text('Driving AB 12345'), findsOneWidget);
    expect(find.text('On leave'), findsOneWidget);
    expect(find.text('Showing 1–3 of 3 drivers'), findsOneWidget);
  });

  testWidgets('loading, then the list', (tester) async {
    final gate = Completer<void>();
    fleet.drivers.listGate = gate;
    await openApp(tester, vehicles, fleet: fleet);
    await typeCredentials(tester);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    await goTo(tester, 'Drivers', settle: false);

    expect(find.text('Loading drivers…'), findsOneWidget);

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Rahim Uddin'), findsOneWidget);
  });

  testWidgets('load failure offers Try again', (tester) async {
    fleet.drivers.listError = networkError;
    await open(tester);

    expect(find.text('Could not load drivers'), findsOneWidget);

    fleet.drivers.listError = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('Rahim Uddin'), findsOneWidget);
  });

  testWidgets('empty list invites adding the first driver', (tester) async {
    fleet.drivers.drivers.clear();
    await open(tester);

    expect(find.text('No drivers yet'), findsOneWidget);
    expect(find.text('Add driver'), findsWidgets);
  });

  testWidgets('searching asks the server, once, after typing stops', (
    tester,
  ) async {
    await open(tester);
    final before = fleet.drivers.queries.length;

    await tester.enterText(
      find.widgetWithText(TextField, 'Search drivers'),
      'karim',
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(fleet.drivers.queries.length, before, reason: 'still debouncing');
    await tester.pumpAndSettle(const Duration(seconds: 1));

    expect(fleet.drivers.queries.length, before + 1);
    expect(fleet.drivers.queries.last['query'], 'karim');
    expect(find.text('Karim Ali'), findsOneWidget);
    expect(find.text('Rahim Uddin'), findsNothing);
  });

  testWidgets('filters combine and Clear filters resets them', (tester) async {
    await open(tester);

    await choose(tester, 'All statuses', 'On leave');
    expect(fleet.drivers.queries.last['status'], DriverStatus.onLeave);
    expect(find.text('Expired Ed'), findsOneWidget);
    expect(find.text('Rahim Uddin'), findsNothing);

    await choose(tester, 'Any licence state', 'Valid');
    expect(find.text('No drivers match your filters'), findsOneWidget);

    await tapText(tester, 'Clear filters');
    expect(fleet.drivers.queries.last['status'], isNull);
    expect(fleet.drivers.queries.last['licenseStatus'], isNull);
    expect(find.text('Rahim Uddin'), findsOneWidget);
  });

  testWidgets(
    'the vehicle filter separates drivers with and without a vehicle',
    (tester) async {
      await open(tester);

      await choose(tester, 'Assigned or not', 'Has a vehicle');

      expect(fleet.drivers.queries.last['assigned'], isTrue);
      expect(find.text('Karim Ali'), findsOneWidget);
      expect(find.text('Rahim Uddin'), findsNothing);
    },
  );

  group('add and edit', () {
    testWidgets('adding a driver sends the form and shows the new driver', (
      tester,
    ) async {
      await open(tester);

      await tapText(tester, 'Add driver');
      await fillField(tester, 'Full name *', '  Nadia Islam ');
      await fillField(tester, 'Licence number *', 'dl 900');
      await pickToday(tester, 'Licence expiry date *');
      await tapText(tester, 'Add driver', last: true);

      final sent = fleet.drivers.created.single;
      expect(sent.fullName, 'Nadia Islam');
      expect(sent.licenseNumber, 'dl 900');
      expect(sent.phone, isNull);
      expect(sent.status, DriverStatus.active);
      expect(find.text('Nadia Islam added'), findsOneWidget);
      expect(find.text('Nadia Islam'), findsWidgets);
    });

    testWidgets('required fields block saving and say what is missing', (
      tester,
    ) async {
      await open(tester);

      await tapText(tester, 'Add driver');
      await tapText(tester, 'Add driver', last: true);

      expect(find.text('Enter the full name.'), findsOneWidget);
      expect(find.text('Enter the licence number.'), findsOneWidget);
      expect(find.text('Choose the licence expiry date.'), findsOneWidget);
      expect(fleet.drivers.created, isEmpty);
    });

    testWidgets('a bad email is caught before the server', (tester) async {
      await open(tester);

      await tapText(tester, 'Add driver');
      await fillField(tester, 'Email', 'nope');

      expect(
        find.textContaining('Enter a valid email address'),
        findsOneWidget,
      );
    });

    testWidgets(
      'a duplicate licence is shown on the licence field and the dialog stays open',
      (tester) async {
        await open(tester);

        await tapText(tester, 'Add driver');
        await fillField(tester, 'Full name *', 'Someone');
        await fillField(tester, 'Licence number *', 'dl 100');
        await pickToday(tester, 'Licence expiry date *');
        await tapText(tester, 'Add driver', last: true);

        expect(
          find.text(
            'Licence number DL 100 is already registered to another driver.',
          ),
          findsOneWidget,
        );
        expect(
          find.text('Someone'),
          findsOneWidget,
          reason: 'the input is kept',
        );
        expect(fleet.drivers.created, isEmpty);

        await fillField(tester, 'Licence number *', 'dl 101');
        expect(
          find.textContaining('already registered'),
          findsNothing,
          reason: 'editing clears the server message',
        );
      },
    );

    testWidgets('a server rule failure is shown as a banner, not lost', (
      tester,
    ) async {
      fleet.drivers.saveError = const ApiException(
        kind: ApiErrorKind.validation,
        statusCode: 422,
        message: 'Karim Ali is currently driving AB 12345. End the assignment first.',
      );
      await open(tester);

      await tapTooltip(tester, 'Edit Karim Ali');
      await tapText(tester, 'Save changes');

      expect(find.textContaining('End the assignment first'), findsOneWidget);
    });

    testWidgets('editing pre-fills the form and saves the change', (
      tester,
    ) async {
      await open(tester);

      await tapTooltip(tester, 'Edit Rahim Uddin');
      expect(find.widgetWithText(TextFormField, 'Rahim Uddin'), findsOneWidget);
      await fillField(tester, 'Full name *', 'Rahim U. Khan');
      await tapText(tester, 'Save changes');

      expect(find.text('Rahim U. Khan updated'), findsOneWidget);
      expect(find.text('Rahim U. Khan'), findsWidgets);
    });

    testWidgets('cancel closes the dialog without saving', (tester) async {
      await open(tester);

      await tapText(tester, 'Add driver');
      await fillField(tester, 'Full name *', 'Ghost');
      await tapText(tester, 'Cancel');

      expect(find.text('Add driver'), findsOneWidget);
      expect(fleet.drivers.created, isEmpty);
    });
  });

  group('delete', () {
    testWidgets('asks first, then deletes', (tester) async {
      await open(tester);

      await tapTooltip(tester, 'Delete Expired Ed');
      expect(find.text('Delete this driver?'), findsOneWidget);
      expect(find.textContaining('assignment history'), findsOneWidget);
      await tapText(tester, 'Delete', last: true);

      expect(find.text('Expired Ed deleted'), findsOneWidget);
      expect(find.text('Expired Ed'), findsNothing);
    });

    testWidgets('cancelling keeps the driver', (tester) async {
      await open(tester);

      await tapTooltip(tester, 'Delete Expired Ed');
      await tapText(tester, 'Cancel');

      expect(find.text('Expired Ed'), findsOneWidget);
    });

    testWidgets('a refusal shows the server reason and the driver stays', (
      tester,
    ) async {
      fleet.drivers.deleteError = const ApiException(
        kind: ApiErrorKind.validation,
        statusCode: 422,
        message: 'Karim Ali is currently driving AB 12345. End the assignment before deleting the driver.',
      );
      await open(tester);

      await tapTooltip(tester, 'Delete Karim Ali');
      await tapText(tester, 'Delete', last: true);

      expect(
        find.textContaining('End the assignment before deleting'),
        findsOneWidget,
      );
      expect(find.text('Karim Ali'), findsOneWidget);
    });
  });

  testWidgets('lays out without overflow at phone, tablet and desktop widths', (
    tester,
  ) async {
    for (final size in const [
      Size(390, 844),
      Size(820, 1000),
      Size(1440, 900),
    ]) {
      await open(tester, size: size);
      expect(find.text('Rahim Uddin'), findsOneWidget, reason: '${size.width}');
      await tapText(tester, 'Add driver');
      expect(find.text('Licence number *'), findsOneWidget);
      await tapText(tester, 'Cancel');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
