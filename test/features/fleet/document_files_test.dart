import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vms_frontend/core/files/file_access.dart';
import 'package:vms_frontend/core/format/sizes.dart';
import 'package:vms_frontend/core/network/api_exception.dart';
import 'package:vms_frontend/models/fleet/expiry_status.dart';
import 'package:vms_frontend/models/fleet/vehicle_document.dart';

import '../../support/fake_fleet.dart';
import '../../support/fake_vehicle_repository.dart';
import '../../support/test_app.dart';

PickedFile file(String name, [int length = 1000]) =>
    PickedFile(name: name, bytes: Uint8List(length)..[0] = 1);

void main() {
  late FakeVehicleRepository vehicles;
  late FakeFleet fleet;

  Future<void> open(WidgetTester tester, {Size size = const Size(1440, 900)}) =>
      openSection(tester, vehicles, fleet, section: 'Documents', size: size);

  String vehicleLabel() => 'AB 12345 · ${vehicles.vehicles[0].displayName}';

  setUp(() {
    vehicles = FakeVehicleRepository([sampleVehicle()]);
    fleet = FakeFleet(
      vehicles: vehicles,
      documents: FakeDocumentRepository([
        sampleDocument(
          id: 1,
          number: 'POL-1',
          fileName: 'policy.pdf',
          fileSize: 120000,
        ),
        sampleDocument(
          id: 2,
          type: DocumentType.permit,
          number: 'PER-2',
          expiryDays: null,
          status: ExpiryStatus.noExpiry,
        ),
      ]),
    );
  });

  group('in the list', () {
    testWidgets(
      'a document with a file shows it, and only that one has View and Download',
      (tester) async {
        await open(tester);

        expect(find.text('File: policy.pdf · 117 KB'), findsOneWidget);
        expect(find.byTooltip('View file of Insurance'), findsOneWidget);
        expect(find.byTooltip('Download file of Insurance'), findsOneWidget);
        expect(find.byTooltip('View file of Permit'), findsNothing);
        expect(find.byTooltip('Download file of Permit'), findsNothing);
      },
    );

    testWidgets('View fetches the file with the token and shows it', (
      tester,
    ) async {
      fleet.documents.fileBytes[1] = Uint8List.fromList([9, 8, 7, 6]);
      await open(tester);

      await tapTooltip(tester, 'View file of Insurance');

      expect(fleet.files.viewed.single.name, 'policy.pdf');
      expect(fleet.files.viewed.single.type, 'application/pdf');
      expect(fleet.files.viewed.single.length, 4);
      expect(fleet.files.saved, isEmpty);
    });

    testWidgets('Download saves the file under its own name', (tester) async {
      await open(tester);

      await tapTooltip(tester, 'Download file of Insurance');

      expect(fleet.files.saved.single.name, 'policy.pdf');
      expect(fleet.files.viewed, isEmpty);
    });

    testWidgets(
      'a file that cannot be fetched is explained and the list is refreshed',
      (tester) async {
        fleet.documents.downloadError = const ApiException(
          kind: ApiErrorKind.notFound,
          statusCode: 404,
          message:
              'This item no longer exists. It may have already been removed.',
        );
        await open(tester);
        final before = fleet.documents.queries.length;

        await tapTooltip(tester, 'View file of Insurance');

        expect(find.textContaining('Could not open the file'), findsOneWidget);
        expect(fleet.files.viewed, isEmpty);
        expect(fleet.documents.queries.length, greaterThan(before));
      },
    );
  });

  group('attaching a file', () {
    Future<void> openAddDialog(WidgetTester tester) async {
      await tapText(tester, 'Add document');
      await choose(tester, 'Select a vehicle', vehicleLabel());
    }

    testWidgets(
      'the document is saved first, then the chosen file is uploaded to it',
      (tester) async {
        fleet.files.next = file('insurance.pdf', 2048);
        await open(tester);

        await openAddDialog(tester);
        expect(find.text('No file attached'), findsOneWidget);
        await tapText(tester, 'Choose file');
        expect(
          find.text('insurance.pdf · 2 KB (uploaded when you save)'),
          findsOneWidget,
        );
        await tapText(tester, 'Add document', last: true);

        expect(fleet.documents.created, hasLength(1));
        final up = fleet.documents.uploaded.single;
        expect(
          up.id,
          500,
          reason: 'uploaded to the document that was just created',
        );
        expect(up.filename, 'insurance.pdf');
        expect(up.length, 2048);
        expect(find.text('Insurance added'), findsOneWidget);
        expect(find.text('File: insurance.pdf · 2 KB'), findsOneWidget);
      },
    );

    testWidgets('no file chosen means no upload', (tester) async {
      await open(tester);

      await openAddDialog(tester);
      await tapText(tester, 'Add document', last: true);

      expect(fleet.documents.created, hasLength(1));
      expect(fleet.documents.uploaded, isEmpty);
    });

    testWidgets('cancelling the chooser changes nothing', (tester) async {
      fleet.files.next = null;
      await open(tester);

      await openAddDialog(tester);
      await tapText(tester, 'Choose file');

      expect(fleet.files.picks, 1);
      expect(find.text('No file attached'), findsOneWidget);
    });

    testWidgets(
      'the wrong kind of file is refused at once and never uploaded',
      (tester) async {
        fleet.files.next = file('virus.exe');
        await open(tester);

        await openAddDialog(tester);
        await tapText(tester, 'Choose file');

        expect(find.text('Choose a PDF, PNG or JPEG file.'), findsOneWidget);
        expect(find.text('No file attached'), findsOneWidget);
        await tapText(tester, 'Add document', last: true);
        expect(fleet.documents.uploaded, isEmpty);
      },
    );

    testWidgets('PNG and JPEG are accepted in any letter case', (tester) async {
      await open(tester);
      for (final name in ['scan.PNG', 'photo.JPG', 'photo.jpeg']) {
        fleet.files.next = file(name);
        await openAddDialog(tester);
        await tapText(tester, 'Choose file');
        expect(find.textContaining('$name ·'), findsOneWidget, reason: name);
        await tapText(tester, 'Cancel');
      }
    });

    testWidgets('a file over 5 MB is refused with its size', (tester) async {
      fleet.files.next = file('big.pdf', maxDocumentFileBytes + 1);
      await open(tester);

      await openAddDialog(tester);
      await tapText(tester, 'Choose file');

      expect(
        find.textContaining('big.pdf is 5.0 MB. The limit is 5.0 MB.'),
        findsOneWidget,
      );
      expect(find.text('No file attached'), findsOneWidget);
    });

    testWidgets('exactly 5 MB is allowed', (tester) async {
      fleet.files.next = file('limit.pdf', maxDocumentFileBytes);
      await open(tester);

      await openAddDialog(tester);
      await tapText(tester, 'Choose file');

      expect(find.textContaining('limit.pdf ·'), findsOneWidget);
    });

    testWidgets('an empty file is refused', (tester) async {
      fleet.files.next = PickedFile(name: 'empty.pdf', bytes: Uint8List(0));
      await open(tester);

      await openAddDialog(tester);
      await tapText(tester, 'Choose file');

      expect(
        find.text('That file is empty. Choose another one.'),
        findsOneWidget,
      );
    });

    testWidgets('a chosen file can be taken back before saving', (
      tester,
    ) async {
      fleet.files.next = file('a.pdf');
      await open(tester);

      await openAddDialog(tester);
      await tapText(tester, 'Choose file');
      await tapText(tester, 'Remove chosen file');

      expect(find.text('No file attached'), findsOneWidget);
      await tapText(tester, 'Add document', last: true);
      expect(fleet.documents.uploaded, isEmpty);
    });

    testWidgets(
      'if the upload fails the document is kept and a retry does not create a second one',
      (tester) async {
        fleet.files.next = file('insurance.pdf');
        fleet.documents.uploadError = const ApiException(
          kind: ApiErrorKind.network,
          message:
              'Cannot reach the server. Check your connection and try again.',
        );
        await open(tester);

        await openAddDialog(tester);
        await tapText(tester, 'Choose file');
        await tapText(tester, 'Add document', last: true);

        expect(
          find.textContaining('The document was saved, but its file was not'),
          findsOneWidget,
        );
        expect(fleet.documents.created, hasLength(1));
        expect(
          find.text('Edit document'),
          findsOneWidget,
          reason: 'the saved document is now being edited',
        );

        fleet.documents.uploadError = null;
        expect(
          find.text('Replace file'),
          findsOneWidget,
          reason: 'the chosen file is kept',
        );
        await tapText(tester, 'Save changes');

        expect(
          fleet.documents.created,
          hasLength(1),
          reason: 'not created twice',
        );
        expect(fleet.documents.documents.length, 3);
        expect(fleet.documents.uploaded.single.filename, 'insurance.pdf');
        expect(find.text('File: insurance.pdf · 1000 B'), findsOneWidget);
      },
    );

    testWidgets(
      'a saved document shows in the list even if the dialog is cancelled after a failed upload',
      (tester) async {
        fleet.files.next = file('insurance.pdf');
        fleet.documents.uploadError = networkError;
        await open(tester);

        await openAddDialog(tester);
        await fillField(tester, 'Document number', 'ZZ-999');
        await tapText(tester, 'Choose file');
        await tapText(tester, 'Add document', last: true);
        await tapText(tester, 'Cancel');

        expect(find.textContaining('ZZ-999'), findsOneWidget);
      },
    );
  });

  group('editing a document that has a file', () {
    testWidgets('shows the current file and offers Replace and Remove', (
      tester,
    ) async {
      await open(tester);

      await tapTooltip(tester, 'Edit Insurance');

      expect(find.text('policy.pdf · 117 KB'), findsOneWidget);
      expect(find.text('Replace file'), findsOneWidget);
      expect(find.text('Remove file'), findsOneWidget);
    });

    testWidgets(
      'Replace uploads the new file and does not delete the old one first',
      (tester) async {
        fleet.files.next = file('new.png', 500);
        await open(tester);

        await tapTooltip(tester, 'Edit Insurance');
        await tapText(tester, 'Replace file');
        await tapText(tester, 'Save changes');

        expect(fleet.documents.uploaded.single.filename, 'new.png');
        expect(fleet.documents.uploaded.single.id, 1);
        expect(fleet.documents.filesDeleted, isEmpty);
      },
    );

    testWidgets('Remove is applied on save, and Undo cancels it', (
      tester,
    ) async {
      await open(tester);

      await tapTooltip(tester, 'Edit Insurance');
      await tapText(tester, 'Remove file');
      expect(
        find.text('The file will be removed when you save'),
        findsOneWidget,
      );
      await tapText(tester, 'Undo');
      expect(find.text('policy.pdf · 117 KB'), findsOneWidget);
      await tapText(tester, 'Remove file');
      await tapText(tester, 'Save changes');

      expect(fleet.documents.filesDeleted, [1]);
      expect(find.text('File: policy.pdf · 117 KB'), findsNothing);
    });

    testWidgets('cancelling after Remove keeps the file', (tester) async {
      await open(tester);

      await tapTooltip(tester, 'Edit Insurance');
      await tapText(tester, 'Remove file');
      await tapText(tester, 'Cancel');

      expect(fleet.documents.filesDeleted, isEmpty);
      expect(find.text('File: policy.pdf · 117 KB'), findsOneWidget);
    });

    testWidgets('a document without a file offers Choose file', (tester) async {
      await open(tester);

      await tapTooltip(tester, 'Edit Permit');

      expect(find.text('No file attached'), findsOneWidget);
      expect(find.text('Choose file'), findsOneWidget);
      expect(find.text('Remove file'), findsNothing);
    });
  });

  testWidgets('fits phone, tablet and desktop with the file controls', (
    tester,
  ) async {
    for (final size in const [
      Size(390, 844),
      Size(820, 1000),
      Size(1440, 900),
    ]) {
      await open(tester, size: size);
      expect(find.text('File: policy.pdf · 117 KB'), findsOneWidget);
      await tapTooltip(tester, 'Edit Insurance');
      await tapText(tester, 'Cancel');
      expect(tester.takeException(), isNull, reason: '${size.width}');
      await tester.pumpWidget(const SizedBox());
    }
  });
}
