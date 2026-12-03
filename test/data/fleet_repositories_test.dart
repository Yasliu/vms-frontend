import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vms_frontend/core/network/api_client.dart';
import 'package:vms_frontend/core/network/api_exception.dart';
import 'package:vms_frontend/data/api_assignment_repository.dart';
import 'package:vms_frontend/data/api_dashboard_repository.dart';
import 'package:vms_frontend/data/api_document_repository.dart';
import 'package:vms_frontend/data/api_driver_repository.dart';
import 'package:vms_frontend/data/api_maintenance_repository.dart';
import 'package:vms_frontend/models/fleet/driver.dart';
import 'package:vms_frontend/models/fleet/expiry_item.dart';
import 'package:vms_frontend/models/fleet/expiry_status.dart';
import 'package:vms_frontend/models/fleet/maintenance_record.dart';
import 'package:vms_frontend/models/fleet/vehicle_document.dart';

// JSON exactly as the Spring Boot API returns it (captured from a live run).
const driverJson = {
  'id': 1,
  'fullName': 'Rahim Uddin',
  'phone': '01700',
  'email': null,
  'licenseNumber': 'DL 100',
  'licenseExpiryDate': '2028-01-06',
  'licenseStatus': 'VALID',
  'licenseDaysRemaining': 400,
  'status': 'ACTIVE',
  'currentVehicleId': null,
  'currentVehicleNumber': null,
};

const documentJson = {
  'id': 1,
  'vehicleId': 1,
  'vehicleNumber': 'DHAKA METRO 1',
  'type': 'INSURANCE',
  'title': null,
  'documentNumber': 'POL-1',
  'issueDate': null,
  'expiryDate': '2026-11-29',
  'expiryStatus': 'EXPIRED',
  'daysRemaining': -3,
  'notes': null,
};

const maintenanceJson = {
  'id': 1,
  'vehicleId': 1,
  'vehicleNumber': 'DHAKA METRO 1',
  'type': 'REPAIR',
  'description': 'Gearbox',
  'status': 'COMPLETED',
  'scheduledDate': '2026-12-02',
  'completedDate': '2026-12-02',
  'cost': 450.25,
  'odometerKm': 88000,
  'serviceProvider': null,
  'notes': null,
  'overdue': false,
};

const assignmentJson = {
  'id': 7,
  'vehicleId': 1,
  'vehicleNumber': 'DHAKA METRO 1',
  'driverId': 1,
  'driverName': 'Rahim Uddin',
  'assignedAt': '2026-12-02T05:07:12.345678Z',
  'unassignedAt': null,
  'active': true,
  'notes': 'day shift',
};

Map<String, Object?> page(
  List<Object?> content, {
  int pageNo = 0,
  int totalPages = 1,
}) => {
  'content': content,
  'page': pageNo,
  'size': 20,
  'totalElements': content.length,
  'totalPages': totalPages,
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

  ApiClient client(Future<http.Response> Function(http.Request) handler) {
    requests = [];
    return ApiClient(
      baseUrl: 'http://api.test',
      tokenProvider: () => 'test-token',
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

  group('drivers', () {
    test(
      'list sends only the filters that are set, and reads every field',
      () async {
        final repo = ApiDriverRepository(
          client((_) async => json(page([driverJson]))),
        );

        final result = await repo.list(
          query: '  rahim ',
          status: DriverStatus.onLeave,
          licenseStatus: ExpiryStatus.expiringSoon,
          assigned: false,
          page: 2,
          size: 10,
        );

        final q = requests.single.url.queryParameters;
        expect(requests.single.url.path, '/api/v1/drivers');
        expect(q, {
          'q': 'rahim',
          'status': 'ON_LEAVE',
          'licenseStatus': 'EXPIRING_SOON',
          'assigned': 'false',
          'page': '2',
          'size': '10',
        });
        expect(requests.single.headers['Authorization'], 'Bearer test-token');
        final d = result.items.single;
        expect(d.fullName, 'Rahim Uddin');
        expect(d.email, isNull);
        expect(d.licenseExpiryDate, DateTime(2028, 1, 6));
        expect(d.licenseStatus, ExpiryStatus.valid);
        expect(d.licenseDaysRemaining, 400);
        expect(d.isAssigned, isFalse);
      },
    );

    test('unset filters are not sent at all', () async {
      final repo = ApiDriverRepository(client((_) async => json(page([]))));

      await repo.list();

      expect(
        requests.single.url.queryParameters.keys,
        unorderedEquals(['page', 'size']),
      );
    });

    test('an assigned driver exposes the vehicle', () async {
      final repo = ApiDriverRepository(
        client(
          (_) async => json(
            page([
              {
                ...driverJson,
                'currentVehicleId': 5,
                'currentVehicleNumber': 'CTG 22',
              },
            ]),
          ),
        ),
      );

      final d = (await repo.list()).items.single;

      expect(d.isAssigned, isTrue);
      expect(d.currentVehicleNumber, 'CTG 22');
    });

    test('fetchAvailable asks for active, unassigned drivers and follows every page', () async {
      final repo = ApiDriverRepository(
        client((r) async {
          final p = int.parse(r.url.queryParameters['page']!);
          return json(
            page(
              [
                {...driverJson, 'id': p + 1},
              ],
              pageNo: p,
              totalPages: 2,
            ),
          );
        }),
      );

      final drivers = await repo.fetchAvailable();

      expect(drivers.map((d) => d.id), [1, 2]);
      expect(requests.first.url.queryParameters['status'], 'ACTIVE');
      expect(requests.first.url.queryParameters['assigned'], 'false');
      expect(requests.first.url.queryParameters['size'], '100');
    });

    test(
      'fetchAvailable does not offer a driver whose licence has expired',
      () async {
        final repo = ApiDriverRepository(
          client(
            (_) async => json(
              page([
                {...driverJson, 'id': 1},
                {
                  ...driverJson,
                  'id': 2,
                  'licenseStatus': 'EXPIRED',
                  'licenseDaysRemaining': -3,
                },
                {
                  ...driverJson,
                  'id': 3,
                  'licenseStatus': 'EXPIRING_SOON',
                  'licenseDaysRemaining': 4,
                },
              ]),
            ),
          ),
        );

        final drivers = await repo.fetchAvailable();

        expect(drivers.map((d) => d.id), [
          1,
          3,
        ], reason: 'expiring soon is still allowed');
      },
    );

    test('create posts the documented body', () async {
      final repo = ApiDriverRepository(
        client((_) async => json(driverJson, 201)),
      );

      await repo.create(
        DriverInput(
          fullName: 'Rahim Uddin',
          phone: null,
          email: 'r@example.com',
          licenseNumber: 'dl 100',
          licenseExpiryDate: DateTime(2028, 1, 6),
          status: DriverStatus.onLeave,
        ),
      );

      expect(requests.single.method, 'POST');
      expect(requests.single.url.path, '/api/v1/drivers');
      expect(jsonDecode(requests.single.body), {
        'fullName': 'Rahim Uddin',
        'phone': null,
        'email': 'r@example.com',
        'licenseNumber': 'dl 100',
        'licenseExpiryDate': '2028-01-06',
        'status': 'ON_LEAVE',
      });
    });

    test('a duplicate licence becomes an error on the licence field', () async {
      final repo = ApiDriverRepository(
        client(
          (_) async => json({
            'title': 'Duplicate licence number',
            'detail': 'A driver with licence number DL 100 already exists',
            'status': 409,
            'licenseNumber': 'DL 100',
          }, 409),
        ),
      );

      final e = await failureOf(
        repo.create(
          DriverInput(
            fullName: 'X',
            phone: null,
            email: null,
            licenseNumber: 'dl 100',
            licenseExpiryDate: DateTime(2028),
            status: DriverStatus.active,
          ),
        ),
      );

      expect(
        e.fieldErrors['licenseNumber'],
        'Licence number DL 100 is already registered to another driver.',
      );
    });

    test('update puts to the driver id', () async {
      final repo = ApiDriverRepository(client((_) async => json(driverJson)));

      await repo.update(
        9,
        DriverInput(
          fullName: 'R',
          phone: null,
          email: null,
          licenseNumber: 'DL 1',
          licenseExpiryDate: DateTime(2028),
          status: DriverStatus.active,
        ),
      );

      expect(requests.single.method, 'PUT');
      expect(requests.single.url.path, '/api/v1/drivers/9');
    });

    test('delete: 204 succeeds; a driver who is driving is refused with the server\'s reason', () async {
      final ok = ApiDriverRepository(
        client((_) async => http.Response('', 204)),
      );
      await ok.delete(4);
      expect(requests.single.method, 'DELETE');
      expect(requests.single.url.path, '/api/v1/drivers/4');

      const reason =
          'Rahim Uddin is currently driving CTG 22. End the assignment before deleting the driver.';
      final refused = ApiDriverRepository(
        client(
          (_) async => json({
            'title': 'Business rule violation',
            'detail': reason,
            'status': 422,
          }, 422),
        ),
      );
      expect((await failureOf(refused.delete(4))).message, reason);
    });

    test(
      'an unknown enum value from the server is reported, not guessed',
      () async {
        final repo = ApiDriverRepository(
          client(
            (_) async => json(
              page([
                {...driverJson, 'status': 'RETIRED'},
              ]),
            ),
          ),
        );

        expect((await failureOf(repo.list())).kind, ApiErrorKind.unexpected);
      },
    );
  });

  group('documents', () {
    test('list filters and parses, including an expired document', () async {
      final repo = ApiDocumentRepository(
        client((_) async => json(page([documentJson]))),
      );

      final result = await repo.list(
        vehicleId: 1,
        type: DocumentType.taxToken,
        expiryStatus: ExpiryStatus.expired,
        query: 'pol',
      );

      expect(requests.single.url.path, '/api/v1/documents');
      expect(requests.single.url.queryParameters, {
        'vehicleId': '1',
        'type': 'TAX_TOKEN',
        'expiryStatus': 'EXPIRED',
        'q': 'pol',
        'page': '0',
        'size': '20',
      });
      final d = result.items.single;
      expect(d.type, DocumentType.insurance);
      expect(d.expiryStatus, ExpiryStatus.expired);
      expect(d.daysRemaining, -3);
      expect(d.expiryDate, DateTime(2026, 11, 29));
      expect(d.issueDate, isNull);
      expect(d.displayTitle, 'Insurance');
    });

    test('a document with no expiry date reads as such', () async {
      final repo = ApiDocumentRepository(
        client(
          (_) async => json(
            page([
              {
                ...documentJson,
                'expiryDate': null,
                'expiryStatus': 'NO_EXPIRY',
                'daysRemaining': null,
                'title': 'Fleet card',
              },
            ]),
          ),
        ),
      );

      final d = (await repo.list()).items.single;

      expect(d.expiryStatus, ExpiryStatus.noExpiry);
      expect(d.expiryDate, isNull);
      expect(d.displayTitle, 'Fleet card');
    });

    test('create sends dates as yyyy-MM-dd and nulls for empty ones', () async {
      final repo = ApiDocumentRepository(
        client((_) async => json(documentJson, 201)),
      );

      await repo.create(
        DocumentInput(
          vehicleId: 3,
          type: DocumentType.fitnessCertificate,
          title: null,
          documentNumber: 'F-1',
          issueDate: null,
          expiryDate: DateTime(2027, 3, 9),
          notes: null,
        ),
      );

      expect(jsonDecode(requests.single.body), {
        'vehicleId': 3,
        'type': 'FITNESS_CERTIFICATE',
        'title': null,
        'documentNumber': 'F-1',
        'issueDate': null,
        'expiryDate': '2027-03-09',
        'notes': null,
      });
    });

    test('server field errors are rewritten', () async {
      final repo = ApiDocumentRepository(
        client(
          (_) async => json({
            'detail': 'One or more fields are invalid.',
            'status': 400,
            'errors': [
              {
                'field': 'expiryDate',
                'message': 'must not be before the issue date',
              },
              {
                'field': 'title',
                'message': 'must not be blank for a document of type OTHER',
              },
            ],
          }, 400),
        ),
      );

      final e = await failureOf(
        repo.create(
          DocumentInput(
            vehicleId: 1,
            type: DocumentType.other,
            title: null,
            documentNumber: null,
            issueDate: null,
            expiryDate: null,
            notes: null,
          ),
        ),
      );

      expect(
        e.fieldErrors['expiryDate'],
        'The expiry date cannot be before the issue date.',
      );
      expect(
        e.fieldErrors['title'],
        'Enter a title for this type of document.',
      );
    });
  });

  group('maintenance', () {
    test(
      'list filters and parses cost, odometer and the overdue flag',
      () async {
        final repo = ApiMaintenanceRepository(
          client((_) async => json(page([maintenanceJson]))),
        );

        final result = await repo.list(
          vehicleId: 1,
          status: MaintenanceStatus.inProgress,
          type: MaintenanceType.tireChange,
          overdue: true,
          query: 'gear',
        );

        expect(requests.single.url.path, '/api/v1/maintenance');
        expect(requests.single.url.queryParameters, {
          'vehicleId': '1',
          'status': 'IN_PROGRESS',
          'type': 'TIRE_CHANGE',
          'overdue': 'true',
          'q': 'gear',
          'page': '0',
          'size': '20',
        });
        final m = result.items.single;
        expect(m.cost, 450.25);
        expect(m.odometerKm, 88000);
        expect(m.completedDate, DateTime(2026, 12, 2));
        expect(m.status, MaintenanceStatus.completed);
        expect(m.overdue, isFalse);
      },
    );

    test('a whole-number cost is still a decimal', () async {
      final repo = ApiMaintenanceRepository(
        client(
          (_) async => json(
            page([
              {...maintenanceJson, 'cost': 200},
            ]),
          ),
        ),
      );

      expect((await repo.list()).items.single.cost, 200.0);
    });

    test('create sends status and cost the way the API expects', () async {
      final repo = ApiMaintenanceRepository(
        client((_) async => json(maintenanceJson, 201)),
      );

      await repo.create(
        MaintenanceInput(
          vehicleId: 2,
          type: MaintenanceType.routineService,
          description: 'Oil change',
          status: MaintenanceStatus.inProgress,
          scheduledDate: DateTime(2026, 12, 2),
          completedDate: null,
          cost: 89.9,
          odometerKm: 45000,
          serviceProvider: 'Speedy Garage',
          notes: null,
        ),
      );

      expect(jsonDecode(requests.single.body), {
        'vehicleId': 2,
        'type': 'ROUTINE_SERVICE',
        'description': 'Oil change',
        'status': 'IN_PROGRESS',
        'scheduledDate': '2026-12-02',
        'completedDate': null,
        'cost': 89.9,
        'odometerKm': 45000,
        'serviceProvider': 'Speedy Garage',
        'notes': null,
      });
    });

    test('a rule refusal (driver still assigned) keeps the server\'s reason', () async {
      const reason =
          'DHAKA 1 is currently driven by Rahim Uddin. End the assignment before starting maintenance.';
      final repo = ApiMaintenanceRepository(
        client(
          (_) async => json({
            'title': 'Business rule violation',
            'detail': reason,
            'status': 422,
          }, 422),
        ),
      );

      final e = await failureOf(
        repo.create(
          MaintenanceInput(
            vehicleId: 1,
            type: MaintenanceType.repair,
            description: 'x',
            status: MaintenanceStatus.inProgress,
            scheduledDate: DateTime(2026, 12, 2),
            completedDate: null,
            cost: null,
            odometerKm: null,
            serviceProvider: null,
            notes: null,
          ),
        ),
      );

      expect(e.message, reason);
    });
  });

  group('assignments', () {
    test('list reads instants as local time and the active flag', () async {
      final repo = ApiAssignmentRepository(
        client((_) async => json(page([assignmentJson]))),
      );

      final result = await repo.list(
        active: true,
        vehicleId: 1,
        driverId: 1,
        query: 'rah',
      );

      expect(requests.single.url.queryParameters, {
        'active': 'true',
        'vehicleId': '1',
        'driverId': '1',
        'q': 'rah',
        'page': '0',
        'size': '20',
      });
      final a = result.items.single;
      expect(a.active, isTrue);
      expect(a.unassignedAt, isNull);
      expect(
        a.assignedAt.toUtc(),
        DateTime.utc(2026, 12, 2, 5, 7, 12, 345, 678),
      );
      expect(a.notes, 'day shift');
    });

    test('assign posts vehicle, driver and notes', () async {
      final repo = ApiAssignmentRepository(
        client((_) async => json(assignmentJson, 201)),
      );

      final a = await repo.assign(
        vehicleId: 1,
        driverId: 2,
        notes: 'day shift',
      );

      expect(requests.single.method, 'POST');
      expect(requests.single.url.path, '/api/v1/assignments');
      expect(jsonDecode(requests.single.body), {
        'vehicleId': 1,
        'driverId': 2,
        'notes': 'day shift',
      });
      expect(a.id, 7);
    });

    test(
      'assigning an unavailable vehicle shows the server\'s plain explanation',
      () async {
        const reason = 'DHAKA METRO 1 is already assigned to Rahim Uddin.';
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
          (await failureOf(repo.assign(vehicleId: 1, driverId: 2))).message,
          reason,
        );
      },
    );

    test('end posts to /{id}/end with no body', () async {
      final repo = ApiAssignmentRepository(
        client(
          (_) async => json({
            ...assignmentJson,
            'active': false,
            'unassignedAt': '2026-12-02T09:00:00Z',
          }),
        ),
      );

      final a = await repo.end(7);

      expect(requests.single.method, 'POST');
      expect(requests.single.url.path, '/api/v1/assignments/7/end');
      expect(requests.single.body, isEmpty);
      expect(a.active, isFalse);
      expect(a.unassignedAt, isNotNull);
    });

    test('ending twice is explained by the server', () async {
      final repo = ApiAssignmentRepository(
        client(
          (_) async => json({
            'title': 'Business rule violation',
            'detail': 'This assignment has already ended.',
            'status': 422,
          }, 422),
        ),
      );

      expect(
        (await failureOf(repo.end(7))).message,
        'This assignment has already ended.',
      );
    });
  });

  group('dashboard', () {
    final dashboardJson = {
      'vehicles': {
        'total': 2,
        'active': 2,
        'inactive': 0,
        'underMaintenance': 0,
        'assigned': 0,
        'available': 2,
      },
      'drivers': {
        'total': 2,
        'active': 2,
        'onLeave': 0,
        'inactive': 0,
        'assigned': 0,
        'available': 2,
      },
      'documents': {'total': 3, 'expired': 1, 'expiringSoon': 1},
      'licenses': {'expired': 0, 'expiringSoon': 1},
      'maintenance': {
        'scheduled': 1,
        'inProgress': 0,
        'overdue': 1,
        'completedLast30Days': 1,
        'costLast30Days': 450.25,
      },
      'expiryWarningDays': 30,
      'vehiclesByType': {'Truck': 1, 'Van': 1},
      'upcomingExpiries': [
        {
          'kind': 'VEHICLE_DOCUMENT',
          'itemId': 1,
          'title': 'Insurance',
          'subject': 'DHAKA METRO 1',
          'subjectId': 1,
          'expiryDate': '2026-11-29',
          'daysRemaining': -3,
          'status': 'EXPIRED',
        },
        {
          'kind': 'DRIVER_LICENSE',
          'itemId': 2,
          'title': 'Driving licence DL 200',
          'subject': 'Karim Ali',
          'subjectId': 2,
          'expiryDate': '2026-12-14',
          'daysRemaining': 12,
          'status': 'EXPIRING_SOON',
        },
      ],
      'upcomingMaintenance': [
        {
          ...maintenanceJson,
          'status': 'SCHEDULED',
          'completedDate': null,
          'overdue': true,
        },
      ],
    };

    test('parses the whole dashboard', () async {
      final repo = ApiDashboardRepository(
        client((_) async => json(dashboardJson)),
      );

      final d = await repo.dashboard();

      expect(requests.single.url.path, '/api/v1/dashboard');
      expect(d.vehicles.total, 2);
      expect(d.vehicles.available, 2);
      expect(d.drivers.onLeave, 0);
      expect(d.documents.expired, 1);
      expect(d.licenses.expiringSoon, 1);
      expect(d.maintenance.overdue, 1);
      expect(d.maintenance.costLast30Days, 450.25);
      expect(d.expiryWarningDays, 30);
      expect(d.vehiclesByType, {'Truck': 1, 'Van': 1});
      expect(d.upcomingExpiries.map((e) => e.kind), [
        ExpiryKind.vehicleDocument,
        ExpiryKind.driverLicense,
      ]);
      expect(d.upcomingExpiries.first.status, ExpiryStatus.expired);
      expect(d.upcomingMaintenance.single.overdue, isTrue);
      expect(d.attentionCount, 1 + 1 + 0 + 1 + 1);
    });

    test(
      'a cost of exactly zero (the server sends an integer) still parses',
      () async {
        final json0 = {
          ...dashboardJson,
          'maintenance': {
            'scheduled': 0,
            'inProgress': 0,
            'overdue': 0,
            'completedLast30Days': 0,
            'costLast30Days': 0,
          },
        };
        final repo = ApiDashboardRepository(client((_) async => json(json0)));

        expect((await repo.dashboard()).maintenance.costLast30Days, 0.0);
      },
    );

    test('a dashboard missing a section is an error, not a crash', () async {
      final broken = {...dashboardJson}..remove('licenses');
      final repo = ApiDashboardRepository(client((_) async => json(broken)));

      expect((await failureOf(repo.dashboard())).kind, ApiErrorKind.unexpected);
    });

    test('expiries sends the window and status, and parses the list', () async {
      final repo = ApiDashboardRepository(
        client((_) async => json(dashboardJson['upcomingExpiries']!)),
      );

      final items = await repo.expiries(
        days: 90,
        status: ExpiryStatus.expiringSoon,
      );

      expect(requests.single.url.path, '/api/v1/expiries');
      expect(requests.single.url.queryParameters, {
        'days': '90',
        'status': 'EXPIRING_SOON',
      });
      expect(items, hasLength(2));
      expect(items.last.subject, 'Karim Ali');
      expect(items.last.daysRemaining, 12);
    });

    test('expiries without arguments sends no query', () async {
      final repo = ApiDashboardRepository(client((_) async => json([])));

      expect(await repo.expiries(), isEmpty);
      expect(requests.single.url.query, isEmpty);
    });

    test('an unknown expiry kind is rejected', () async {
      final repo = ApiDashboardRepository(
        client(
          (_) async => json([
            {
              'kind': 'SOMETHING_NEW',
              'itemId': 1,
              'title': 't',
              'subject': 's',
              'subjectId': 1,
              'expiryDate': '2026-01-01',
              'daysRemaining': 1,
              'status': 'EXPIRED',
            },
          ]),
        ),
      );

      expect((await failureOf(repo.expiries())).kind, ApiErrorKind.unexpected);
    });
  });
}
