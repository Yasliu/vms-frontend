import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vms_frontend/core/format/sizes.dart';
import 'package:vms_frontend/core/network/api_client.dart';
import 'package:vms_frontend/core/network/api_exception.dart';
import 'package:vms_frontend/data/api_assignment_repository.dart';
import 'package:vms_frontend/data/api_document_repository.dart';
import 'package:vms_frontend/data/api_driver_repository.dart';
import 'package:vms_frontend/data/api_maintenance_repository.dart';
import 'package:vms_frontend/data/api_vehicle_repository.dart';
import 'package:vms_frontend/data/fleet_error_mapper.dart';
import 'package:vms_frontend/models/fleet/vehicle_document.dart';
import 'package:vms_frontend/models/vehicle.dart';

const documentJson = {
  'id': 4,
  'vehicleId': 1,
  'vehicleNumber': 'AB 12345',
  'type': 'TAX_TOKEN',
  'title': null,
  'documentNumber': null,
  'issueDate': null,
  'expiryDate': '2027-01-01',
  'expiryStatus': 'VALID',
  'daysRemaining': 100,
  'notes': null,
  'hasFile': true,
  'fileName': 'tax.pdf',
  'fileContentType': 'application/pdf',
  'fileSize': 2048,
};

const vehicleJson = {
  'id': 9,
  'vehicleNumber': 'XY 1',
  'company': 'Acme',
  'type': 'Truck',
  'brand': 'Volvo',
  'model': 'FH',
  'status': 'MAINTENANCE',
};

http.Response json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {
    'content-type': status >= 400
        ? 'application/problem+json'
        : 'application/json',
  },
);

void main() {
  late List<http.Request> requests;

  ApiClient client(
    Future<http.Response> Function(http.Request) handler, {
    String? token = 'tok',
  }) {
    requests = [];
    return ApiClient(
      baseUrl: 'http://api.test',
      tokenProvider: () => token,
      httpClient: MockClient((r) {
        requests.add(r);
        return handler(r);
      }),
    );
  }

  Future<ApiException> failureOf(Future<Object?> call) async {
    try {
      await call;
    } on ApiException catch (e) {
      return e;
    }
    fail('Expected an ApiException');
  }

  group('document files', () {
    final pdf = Uint8List.fromList([0x25, 0x50, 0x44, 0x46, 0x2d, 1, 2, 3]);

    test(
      'upload sends one multipart part named file with the real bytes',
      () async {
        final repo = ApiDocumentRepository(
          client((_) async => json(documentJson)),
        );

        final doc = await repo.uploadFile(4, filename: 'tax.pdf', bytes: pdf);

        final r = requests.single;
        expect(r.method, 'POST');
        expect(r.url.path, '/api/v1/documents/4/file');
        expect(
          r.headers['content-type'],
          startsWith('multipart/form-data; boundary='),
        );
        expect(r.headers['Authorization'], 'Bearer tok');
        final body = latin1.decode(r.bodyBytes);
        expect(body, contains('name="file"'));
        expect(body, contains('filename="tax.pdf"'));
        expect(r.bodyBytes.length, greaterThan(pdf.length));
        expect(latin1.decode(pdf), isNotEmpty);
        expect(body, contains(latin1.decode(pdf)));
        expect(doc.hasFile, isTrue);
        expect(doc.fileName, 'tax.pdf');
        expect(doc.fileContentType, 'application/pdf');
        expect(doc.fileSize, 2048);
        expect(doc.type, DocumentType.taxToken);
      },
    );

    test('a document without a file reads as having none', () async {
      final repo = ApiDocumentRepository(
        client(
          (_) async => json({
            'content': [
              {
                ...documentJson,
                'hasFile': false,
                'fileName': null,
                'fileContentType': null,
                'fileSize': null,
              },
            ],
            'page': 0,
            'size': 20,
            'totalElements': 1,
            'totalPages': 1,
          }),
        ),
      );

      final d = (await repo.list()).items.single;

      expect(d.hasFile, isFalse);
      expect(d.fileSize, isNull);
    });

    test('upload is refused before the network when signed out', () async {
      final repo = ApiDocumentRepository(
        client((_) async => json(documentJson), token: null),
      );

      final e = await failureOf(
        repo.uploadFile(4, filename: 'a.pdf', bytes: pdf),
      );

      expect(e.kind, ApiErrorKind.unauthorized);
      expect(requests, isEmpty);
    });

    test('a file of the wrong kind is explained in plain words', () async {
      final repo = ApiDocumentRepository(
        client(
          (_) async => json({
            'detail': 'One or more fields are invalid.',
            'status': 400,
            'errors': [
              {'field': 'file', 'message': 'must be a PDF, PNG or JPEG file'},
            ],
          }, 400),
        ),
      );

      final e = await failureOf(
        repo.uploadFile(4, filename: 'a.exe', bytes: pdf),
      );

      expect(e.message, 'Choose a PDF, PNG or JPEG file.');
    });

    test(
      'an empty file and an oversized file each get their own message',
      () async {
        final empty = ApiDocumentRepository(
          client(
            (_) async => json({
              'status': 400,
              'errors': [
                {'field': 'file', 'message': 'must not be empty'},
              ],
            }, 400),
          ),
        );
        expect(
          (await failureOf(empty.uploadFile(4, filename: 'a.pdf', bytes: pdf)))
              .message,
          contains('empty'),
        );

        final big = ApiDocumentRepository(
          client(
            (_) async => json({
              'title': 'File too large',
              'detail': 'The file is too large. The limit is 5 MB.',
              'status': 413,
            }, 413),
          ),
        );
        final e = await failureOf(
          big.uploadFile(4, filename: 'a.pdf', bytes: pdf),
        );
        expect(e.message, 'The file is too large. The limit is 5 MB.');
        expect(e.kind, ApiErrorKind.validation);
      },
    );

    test('uploading to a deleted document says so', () async {
      final repo = ApiDocumentRepository(
        client((_) async => json({'status': 404, 'detail': 'x'}, 404)),
      );

      expect(
        (await failureOf(repo.uploadFile(4, filename: 'a.pdf', bytes: pdf)))
            .message,
        contains('no longer exists'),
      );
    });

    test(
      'download returns the exact bytes and asks for any content type',
      () async {
        final repo = ApiDocumentRepository(
          client(
            (_) async => http.Response.bytes(
              pdf,
              200,
              headers: {'content-type': 'application/pdf'},
            ),
          ),
        );

        final bytes = await repo.downloadFile(4);

        expect(bytes, pdf);
        expect(requests.single.url.path, '/api/v1/documents/4/file');
        expect(requests.single.headers['Accept'], '*/*');
        expect(requests.single.headers['Authorization'], 'Bearer tok');
      },
    );

    test('download of a missing file is an explained 404', () async {
      final repo = ApiDocumentRepository(
        client((_) async => json({'status': 404, 'detail': 'x'}, 404)),
      );

      expect(
        (await failureOf(repo.downloadFile(4))).message,
        contains('no longer exists'),
      );
    });

    test('deleting the file is a DELETE on /file', () async {
      final repo = ApiDocumentRepository(
        client((_) async => http.Response('', 204)),
      );

      await repo.deleteFile(4);

      expect(requests.single.method, 'DELETE');
      expect(requests.single.url.path, '/api/v1/documents/4/file');
    });

    test('the mapper handles every upload failure', () {
      final other = FleetErrorMapper.forUpload(
        const ApiException(kind: ApiErrorKind.network, message: 'down'),
      );
      expect(other.message, 'down');
      final rule = FleetErrorMapper.forUpload(
        const ApiException(
          kind: ApiErrorKind.validation,
          statusCode: 422,
          message: 'rule',
        ),
      );
      expect(rule.message, 'rule');
    });
  });

  group('sizes', () {
    test('are described in the right unit', () {
      expect(describeBytes(0), '0 B');
      expect(describeBytes(950), '950 B');
      expect(describeBytes(1024), '1 KB');
      expect(describeBytes(120 * 1024), '120 KB');
      expect(describeBytes(1536 * 1024), '1.5 MB');
      expect(describeBytes(maxDocumentFileBytes), '5.0 MB');
    });
  });

  group('sorting', () {
    test('every list sends the chosen sort and omits it when unset', () async {
      Map<String, Object?> page() => {
        'content': <Object?>[],
        'page': 0,
        'size': 20,
        'totalElements': 0,
        'totalPages': 0,
      };

      final drivers = ApiDriverRepository(client((_) async => json(page())));
      await drivers.list(sort: 'fullName,asc,ignorecase');
      expect(
        requests.single.url.queryParameters['sort'],
        'fullName,asc,ignorecase',
      );

      final docs = ApiDocumentRepository(client((_) async => json(page())));
      await docs.list(sort: 'vehicle.vehicleNumber,asc');
      expect(
        requests.single.url.queryParameters['sort'],
        'vehicle.vehicleNumber,asc',
      );

      final maint = ApiMaintenanceRepository(client((_) async => json(page())));
      await maint.list(sort: 'cost,desc');
      expect(requests.single.url.queryParameters['sort'], 'cost,desc');

      final assigns = ApiAssignmentRepository(
        client((_) async => json(page())),
      );
      await assigns.list(sort: 'driver.fullName,asc');
      expect(
        requests.single.url.queryParameters['sort'],
        'driver.fullName,asc',
      );

      await assigns.list();
      expect(requests.last.url.queryParameters.containsKey('sort'), isFalse);
    });
  });

  group('vehicles are listed by the server', () {
    test('every filter, the sort and the page go in the query', () async {
      final repo = ApiVehicleRepository(
        client(
          (_) async => json({
            'content': [vehicleJson],
            'page': 1,
            'size': 20,
            'totalElements': 21,
            'totalPages': 2,
          }),
        ),
      );

      final result = await repo.list(
        query: '  ab ',
        status: VehicleStatus.maintenance,
        type: 'Truck',
        company: 'Acme',
        assigned: false,
        sort: 'vehicleNumber,desc',
        page: 1,
      );

      expect(requests.single.url.path, '/api/v1/vehicles');
      expect(requests.single.url.queryParameters, {
        'q': 'ab',
        'status': 'MAINTENANCE',
        'type': 'Truck',
        'company': 'Acme',
        'assigned': 'false',
        'sort': 'vehicleNumber,desc',
        'page': '1',
        'size': '20',
      });
      expect(result.totalElements, 21);
      expect(result.hasPrevious, isTrue);
      expect(result.hasNext, isFalse);
      expect(result.items.single.status, VehicleStatus.maintenance);
      expect(result.items.single.vehicleNumber, 'XY 1');
    });

    test('with no filters only paging is sent', () async {
      final repo = ApiVehicleRepository(
        client(
          (_) async => json({
            'content': <Object?>[],
            'page': 0,
            'size': 20,
            'totalElements': 0,
            'totalPages': 0,
          }),
        ),
      );

      await repo.list();

      expect(
        requests.single.url.queryParameters.keys,
        unorderedEquals(['page', 'size']),
      );
    });

    test(
      'an unknown status from the server is an error, not a guess',
      () async {
        final repo = ApiVehicleRepository(
          client(
            (_) async => json({
              'content': [
                {...vehicleJson, 'status': 'UNDER_MAINTENANCE'},
              ],
              'page': 0,
              'size': 20,
              'totalElements': 1,
              'totalPages': 1,
            }),
          ),
        );

        expect((await failureOf(repo.list())).kind, ApiErrorKind.unexpected);
      },
    );

    test('the status names are the API names', () async {
      final repo = ApiVehicleRepository(
        client((_) async => json(vehicleJson, 201)),
      );

      await repo.create(
        const VehicleInput(
          vehicleNumber: 'X',
          company: 'c',
          type: 't',
          brand: 'b',
          model: 'm',
          status: VehicleStatus.maintenance,
        ),
      );

      expect(jsonDecode(requests.single.body)['status'], 'MAINTENANCE');
    });
  });

  group('changing the driver', () {
    test('posts to /change with vehicle, driver and notes', () async {
      final repo = ApiAssignmentRepository(
        client(
          (_) async => json({
            'id': 8,
            'vehicleId': 1,
            'vehicleNumber': 'AB 12345',
            'driverId': 2,
            'driverName': 'Karim',
            'assignedAt': '2026-12-03T05:00:00Z',
            'unassignedAt': null,
            'active': true,
            'notes': 'swap',
          }, 201),
        ),
      );

      final a = await repo.change(vehicleId: 1, driverId: 2, notes: 'swap');

      expect(requests.single.method, 'POST');
      expect(requests.single.url.path, '/api/v1/assignments/change');
      expect(jsonDecode(requests.single.body), {
        'vehicleId': 1,
        'driverId': 2,
        'notes': 'swap',
      });
      expect(a.driverName, 'Karim');
      expect(a.active, isTrue);
    });

    test('a refused change shows the server reason', () async {
      const reason = 'Karim is already driving CD 67890.';
      final repo = ApiAssignmentRepository(
        client(
          (_) async => json({
            'title': 'Business rule violation',
            'detail': reason,
            'status': 422,
          }, 422),
        ),
      );

      expect(
        (await failureOf(repo.change(vehicleId: 1, driverId: 2))).message,
        reason,
      );
    });
  });
}
