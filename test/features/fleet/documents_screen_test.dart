import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vms_frontend/core/network/api_exception.dart';
import 'package:vms_frontend/models/fleet/expiry_status.dart';
import 'package:vms_frontend/models/fleet/vehicle_document.dart';

import '../../support/fake_fleet.dart';
import '../../support/fake_vehicle_repository.dart';
import '../../support/test_app.dart';

void main() {
  late FakeVehicleRepository vehicles;
  late FakeFleet fleet;

  Future<void> open(WidgetTester tester, {Size size = const Size(1440, 900)}) =>
      openSection(tester, vehicles, fleet, section: 'Documents', size: size);

  setUp(() {
    vehicles = FakeVehicleRepository([
      sampleVehicle(),
      sampleVehicle(id: 2, number: 'CD 67890', type: 'Van'),
    ]);
    fleet = FakeFleet(
      vehicles: vehicles,
      documents: FakeDocumentRepository([
        sampleDocument(
          id: 1,
          number: 'POL-1',
          expiryDays: -3,
          status: ExpiryStatus.expired,
        ),
        sampleDocument(
          id: 2,
          type: DocumentType.taxToken,
          number: 'TAX-9',
          expiryDays: 9,
          status: ExpiryStatus.expiringSoon,
        ),
        sampleDocument(
          id: 3,
          vehicleId: 2,
          vehicleNumber: 'CD 67890',
          type: DocumentType.registration,
          number: 'REG-5',
          expiryDays: null,
          status: ExpiryStatus.noExpiry,
        ),
        sampleDocument(
          id: 4,
          vehicleId: 2,
          vehicleNumber: 'CD 67890',
          type: DocumentType.other,
          title: 'Fleet card',
          number: null,
          expiryDays: 400,
          status: ExpiryStatus.valid,
        ),
      ]),
    );
  });

  testWidgets('shows each document with its expiry state in words', (
    tester,
  ) async {
    await open(tester);

    expect(find.text('Expired 3 days ago'), findsOneWidget);
    expect(find.text('Expires in 9 days'), findsOneWidget);
    expect(find.text('No expiry'), findsOneWidget);
    expect(find.textContaining('Valid until'), findsOneWidget);
    expect(find.text('Fleet card'), findsOneWidget);
    expect(find.text('Tax token'), findsOneWidget);
    expect(find.text('Showing 1–4 of 4 documents'), findsOneWidget);
  });

  testWidgets('filters by expiry state and type through the server', (
    tester,
  ) async {
    await open(tester);

    await choose(tester, 'Any expiry state', 'Expired');
    expect(fleet.documents.queries.last['expiryStatus'], ExpiryStatus.expired);
    expect(find.text('Insurance'), findsOneWidget);
    expect(find.text('Tax token'), findsNothing);
  });

  testWidgets('filtering to nothing explains and offers to clear', (
    tester,
  ) async {
    await open(tester);

    await choose(tester, 'All types', 'Permit');

    expect(find.text('No documents match your filters'), findsOneWidget);
    await tapText(tester, 'Clear filters');
    expect(find.text('Showing 1–4 of 4 documents'), findsOneWidget);
  });

  testWidgets('search by document number', (tester) async {
    await open(tester);

    await tester.enterText(
      find.widgetWithText(TextField, 'Search documents'),
      'tax-9',
    );
    await tester.pumpAndSettle(const Duration(seconds: 1));

    expect(fleet.documents.queries.last['query'], 'tax-9');
    expect(find.text('Tax token'), findsOneWidget);
    expect(find.text('Insurance'), findsNothing);
  });

  testWidgets('empty state invites adding a document', (tester) async {
    fleet.documents.documents.clear();
    await open(tester);

    expect(find.text('No documents yet'), findsOneWidget);
  });

  testWidgets('load failure and retry', (tester) async {
    fleet.documents.listError = networkError;
    await open(tester);
    expect(find.text('Could not load documents'), findsOneWidget);

    fleet.documents.listError = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Expired 3 days ago'), findsOneWidget);
  });

  group('add', () {
    testWidgets('choose a vehicle, a type and an expiry date', (tester) async {
      await open(tester);

      await tapText(tester, 'Add document');
      await choose(
        tester,
        'Select a vehicle',
        'CD 67890 · ${vehicles.vehicles[1].displayName}',
      );
      await fillField(tester, 'Document number', ' INS-77 ');
      await pickToday(tester, 'Expiry date');
      await tapText(tester, 'Add document', last: true);

      final sent = fleet.documents.created.single;
      expect(sent.vehicleId, 2);
      expect(sent.type, DocumentType.insurance);
      expect(sent.documentNumber, 'INS-77');
      expect(sent.expiryDate, isNotNull);
      expect(sent.title, isNull);
      expect(find.text('Insurance added'), findsOneWidget);
    });

    testWidgets('a vehicle is required', (tester) async {
      await open(tester);

      await tapText(tester, 'Add document');
      await tapText(tester, 'Add document', last: true);

      expect(find.text('Choose the vehicle.'), findsOneWidget);
      expect(fleet.documents.created, isEmpty);
    });

    testWidgets('type Other needs a title', (tester) async {
      await open(tester);

      await tapText(tester, 'Add document');
      await choose(
        tester,
        'Select a vehicle',
        'AB 12345 · ${vehicles.vehicles[0].displayName}',
      );
      await choose(tester, 'Insurance', 'Other');
      await tapText(tester, 'Add document', last: true);

      expect(
        find.text('Enter a title for this type of document.'),
        findsOneWidget,
      );
      expect(fleet.documents.created, isEmpty);
    });

    testWidgets('server field errors appear on their fields', (tester) async {
      fleet.documents.saveError = const ApiException(
        kind: ApiErrorKind.validation,
        statusCode: 400,
        message: 'Please correct the highlighted fields.',
        fieldErrors: {
          'expiryDate': 'The expiry date cannot be before the issue date.',
        },
      );
      await open(tester);

      await tapText(tester, 'Add document');
      await choose(
        tester,
        'Select a vehicle',
        'AB 12345 · ${vehicles.vehicles[0].displayName}',
      );
      await tapText(tester, 'Add document', last: true);

      expect(
        find.text('The expiry date cannot be before the issue date.'),
        findsOneWidget,
      );
    });
  });

  testWidgets('expiry before issue date is caught before sending', (
    tester,
  ) async {
    await open(tester);

    await tapTooltip(tester, 'Edit Insurance');
    await tester.pumpAndSettle();
    await pickToday(tester, 'Issue date');
    await tapText(tester, 'Save changes');

    expect(
      find.text('The expiry date cannot be before the issue date.'),
      findsOneWidget,
    );
  });

  testWidgets('editing saves changes', (tester) async {
    await open(tester);

    await tapTooltip(tester, 'Edit Tax token');
    await fillField(tester, 'Document number', 'TAX-10');
    await tapText(tester, 'Save changes');

    expect(find.text('Tax token updated'), findsOneWidget);
    expect(find.textContaining('TAX-10'), findsOneWidget);
  });

  testWidgets('delete asks, then removes', (tester) async {
    await open(tester);

    await tapTooltip(tester, 'Delete Tax token');
    expect(find.text('Delete this document?'), findsOneWidget);
    await tapText(tester, 'Delete', last: true);

    expect(find.text('Tax token deleted'), findsOneWidget);
    expect(find.text('Expires in 9 days'), findsNothing);
  });

  testWidgets('a failed delete says why and keeps the row', (tester) async {
    fleet.documents.deleteError = networkError;
    await open(tester);

    await tapTooltip(tester, 'Delete Tax token');
    await tapText(tester, 'Delete', last: true);

    expect(
      find.textContaining('Could not delete the document'),
      findsOneWidget,
    );
    expect(find.text('Expires in 9 days'), findsOneWidget);
  });

  testWidgets('fits phone, tablet and desktop', (tester) async {
    for (final size in const [
      Size(390, 844),
      Size(820, 1000),
      Size(1440, 900),
    ]) {
      await open(tester, size: size);
      expect(find.text('Expired 3 days ago'), findsOneWidget);
      await tapText(tester, 'Add document');
      await tapText(tester, 'Cancel');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
