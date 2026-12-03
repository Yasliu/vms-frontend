import 'dart:async';
import 'dart:typed_data';

import 'package:vms_frontend/core/files/file_access.dart';
import 'package:vms_frontend/core/network/api_exception.dart';
import 'package:vms_frontend/data/assignment_repository.dart';
import 'package:vms_frontend/data/dashboard_repository.dart';
import 'package:vms_frontend/data/document_repository.dart';
import 'package:vms_frontend/data/driver_repository.dart';
import 'package:vms_frontend/data/maintenance_repository.dart';
import 'package:vms_frontend/features/fleet/fleet_services.dart';
import 'package:vms_frontend/models/fleet/assignment.dart';
import 'package:vms_frontend/models/fleet/dashboard.dart';
import 'package:vms_frontend/models/fleet/driver.dart';
import 'package:vms_frontend/models/fleet/expiry_item.dart';
import 'package:vms_frontend/models/fleet/expiry_status.dart';
import 'package:vms_frontend/models/fleet/maintenance_record.dart';
import 'package:vms_frontend/models/fleet/page_result.dart';
import 'package:vms_frontend/models/fleet/vehicle_document.dart';

import 'fake_vehicle_repository.dart';

/// Midnight today, the same kind of value the real parser produces.
DateTime day(int offset) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day).add(Duration(days: offset));
}

Driver sampleDriver({
  int id = 1,
  String name = 'Rahim Uddin',
  String license = 'DL 100',
  int licenseDays = 400,
  ExpiryStatus licenseStatus = ExpiryStatus.valid,
  DriverStatus status = DriverStatus.active,
  String? phone = '01700-000000',
  String? email,
  int? vehicleId,
  String? vehicleNumber,
}) => Driver(
  id: id,
  fullName: name,
  phone: phone,
  email: email,
  licenseNumber: license,
  licenseExpiryDate: day(licenseDays),
  licenseStatus: licenseStatus,
  licenseDaysRemaining: licenseDays,
  status: status,
  currentVehicleId: vehicleId,
  currentVehicleNumber: vehicleNumber,
);

VehicleDocument sampleDocument({
  int id = 1,
  int vehicleId = 1,
  String vehicleNumber = 'AB 12345',
  DocumentType type = DocumentType.insurance,
  String? title,
  String? number = 'POL-1',
  int? expiryDays = 200,
  ExpiryStatus status = ExpiryStatus.valid,
  String? fileName,
  int fileSize = 120000,
}) => VehicleDocument(
  id: id,
  vehicleId: vehicleId,
  vehicleNumber: vehicleNumber,
  type: type,
  title: title,
  documentNumber: number,
  issueDate: null,
  expiryDate: expiryDays == null ? null : day(expiryDays),
  expiryStatus: status,
  daysRemaining: expiryDays,
  notes: null,
  fileName: fileName,
  fileContentType: fileName == null ? null : 'application/pdf',
  fileSize: fileName == null ? null : fileSize,
);

MaintenanceRecord sampleMaintenance({
  int id = 1,
  int vehicleId = 1,
  String vehicleNumber = 'AB 12345',
  String description = 'Replace brake pads',
  MaintenanceStatus status = MaintenanceStatus.scheduled,
  int scheduledDays = 5,
  bool overdue = false,
  double? cost,
}) => MaintenanceRecord(
  id: id,
  vehicleId: vehicleId,
  vehicleNumber: vehicleNumber,
  type: MaintenanceType.repair,
  description: description,
  status: status,
  scheduledDate: day(scheduledDays),
  completedDate: status == MaintenanceStatus.completed
      ? day(scheduledDays)
      : null,
  cost: cost,
  odometerKm: null,
  serviceProvider: null,
  notes: null,
  overdue: overdue,
);

Assignment sampleAssignment({
  int id = 1,
  int vehicleId = 1,
  String vehicleNumber = 'AB 12345',
  int driverId = 1,
  String driverName = 'Rahim Uddin',
  bool active = true,
}) => Assignment(
  id: id,
  vehicleId: vehicleId,
  vehicleNumber: vehicleNumber,
  driverId: driverId,
  driverName: driverName,
  assignedAt: DateTime(2026, 6, 1, 9, 30),
  unassignedAt: active ? null : DateTime(2026, 6, 2, 17, 0),
  active: active,
  notes: null,
);

ExpiryItem sampleExpiry({
  ExpiryKind kind = ExpiryKind.vehicleDocument,
  int id = 1,
  String title = 'Insurance',
  String subject = 'AB 12345',
  int subjectId = 1,
  int days = -3,
  ExpiryStatus status = ExpiryStatus.expired,
}) => ExpiryItem(
  kind: kind,
  itemId: id,
  title: title,
  subject: subject,
  subjectId: subjectId,
  expiryDate: day(days),
  daysRemaining: days,
  status: status,
);

Dashboard sampleDashboard({
  int expiredDocs = 2,
  int soonDocs = 3,
  int expiredLicences = 1,
  int soonLicences = 4,
  int overdue = 5,
  List<ExpiryItem>? expiries,
  List<MaintenanceRecord>? upcoming,
}) => Dashboard(
  vehicles: const DashboardVehicles(
    total: 12,
    active: 9,
    inactive: 1,
    underMaintenance: 2,
    assigned: 6,
    available: 3,
  ),
  drivers: const DashboardDrivers(
    total: 8,
    active: 7,
    onLeave: 1,
    inactive: 0,
    assigned: 6,
    available: 1,
  ),
  documents: DashboardDocuments(
    total: 30,
    expired: expiredDocs,
    expiringSoon: soonDocs,
  ),
  licenses: DashboardLicenses(
    expired: expiredLicences,
    expiringSoon: soonLicences,
  ),
  maintenance: DashboardMaintenance(
    scheduled: 7,
    inProgress: 2,
    overdue: overdue,
    completedLast30Days: 11,
    costLast30Days: 1234.5,
  ),
  expiryWarningDays: 30,
  vehiclesByType: const {'Truck': 6, 'Van': 4, 'Car': 2},
  upcomingExpiries: expiries ?? [sampleExpiry()],
  upcomingMaintenance:
      upcoming ?? [sampleMaintenance(overdue: true, scheduledDays: -2)],
);

PageResult<T> _page<T>(List<T> all, int page, int size) {
  final from = page * size;
  final items = from >= all.length
      ? <T>[]
      : all.sublist(
          from,
          (from + size) > all.length ? all.length : from + size,
        );
  return PageResult<T>(
    items: items,
    page: page,
    size: size,
    totalElements: all.length,
    totalPages: all.isEmpty ? 0 : (all.length + size - 1) ~/ size,
  );
}

const _networkDown = ApiException(
  kind: ApiErrorKind.network,
  message: 'Cannot reach the server. Check your connection and try again.',
);

/// Shared failure and "in flight" controls for the fakes.
mixin FakeControls {
  /// While set, [list] waits for it to complete.
  Completer<void>? listGate;
  ApiException? listError;
  ApiException? saveError;
  ApiException? deleteError;
  int listCalls = 0;

  Future<void> beforeList() async {
    listCalls++;
    if (listGate != null) await listGate!.future;
    if (listError != null) throw listError!;
  }
}

class FakeDriverRepository with FakeControls implements DriverRepository {
  FakeDriverRepository([List<Driver> seed = const []])
    : drivers = List.of(seed);

  final List<Driver> drivers;
  final List<Map<String, Object?>> queries = [];
  int _nextId = 500;
  List<Driver>? availableOverride;

  @override
  Future<PageResult<Driver>> list({
    String? query,
    DriverStatus? status,
    ExpiryStatus? licenseStatus,
    bool? assigned,
    int page = 0,
    int size = 20,
    String? sort,
  }) async {
    queries.add({
      'query': query,
      'status': status,
      'licenseStatus': licenseStatus,
      'assigned': assigned,
      'sort': sort,
      'page': page,
    });
    await beforeList();
    final q = (query ?? '').trim().toLowerCase();
    final filtered = drivers.where((d) {
      if (q.isNotEmpty &&
          !d.fullName.toLowerCase().contains(q) &&
          !d.licenseNumber.toLowerCase().contains(q)) {
        return false;
      }
      if (status != null && d.status != status) return false;
      if (licenseStatus != null && d.licenseStatus != licenseStatus) {
        return false;
      }
      if (assigned != null && d.isAssigned != assigned) return false;
      return true;
    }).toList();
    return _page(filtered, page, size);
  }

  @override
  Future<List<Driver>> fetchAvailable() async {
    await beforeList();
    return availableOverride ??
        drivers
            .where(
              (d) =>
                  d.status == DriverStatus.active &&
                  !d.isAssigned &&
                  d.licenseStatus != ExpiryStatus.expired,
            )
            .toList();
  }

  Driver _from(int id, DriverInput i) => Driver(
    id: id,
    fullName: i.fullName,
    phone: i.phone,
    email: i.email,
    licenseNumber: i.licenseNumber.trim().toUpperCase(),
    licenseExpiryDate: i.licenseExpiryDate,
    licenseStatus: ExpiryStatus.valid,
    licenseDaysRemaining: 100,
    status: i.status,
    currentVehicleId: null,
    currentVehicleNumber: null,
  );

  final List<DriverInput> created = [];

  @override
  Future<Driver> create(DriverInput input) async {
    if (saveError != null) throw saveError!;
    final license = input.licenseNumber.trim().toUpperCase();
    if (drivers.any((d) => d.licenseNumber == license)) {
      throw ApiException(
        kind: ApiErrorKind.conflict,
        statusCode: 409,
        message:
            'Licence number $license is already registered to another driver.',
        fieldErrors: {
          'licenseNumber':
              'Licence number $license is already registered to another driver.',
        },
      );
    }
    created.add(input);
    final driver = _from(_nextId++, input);
    drivers.add(driver);
    return driver;
  }

  @override
  Future<Driver> update(int id, DriverInput input) async {
    if (saveError != null) throw saveError!;
    final index = drivers.indexWhere((d) => d.id == id);
    drivers[index] = _from(id, input);
    return drivers[index];
  }

  @override
  Future<void> delete(int id) async {
    if (deleteError != null) throw deleteError!;
    drivers.removeWhere((d) => d.id == id);
  }
}

class FakeDocumentRepository with FakeControls implements DocumentRepository {
  FakeDocumentRepository([List<VehicleDocument> seed = const []])
    : documents = List.of(seed);

  final List<VehicleDocument> documents;
  final List<Map<String, Object?>> queries = [];
  final List<DocumentInput> created = [];
  final List<({int id, String filename, int length})> uploaded = [];
  final List<int> filesDeleted = [];
  final Map<int, Uint8List> fileBytes = {};
  int _nextId = 500;

  @override
  Future<PageResult<VehicleDocument>> list({
    int? vehicleId,
    DocumentType? type,
    ExpiryStatus? expiryStatus,
    String? query,
    int page = 0,
    int size = 20,
    String? sort,
  }) async {
    queries.add({
      'vehicleId': vehicleId,
      'type': type,
      'expiryStatus': expiryStatus,
      'query': query,
      'sort': sort,
      'page': page,
    });
    await beforeList();
    final q = (query ?? '').trim().toLowerCase();
    final filtered = documents.where((d) {
      if (vehicleId != null && d.vehicleId != vehicleId) return false;
      if (type != null && d.type != type) return false;
      if (expiryStatus != null && d.expiryStatus != expiryStatus) return false;
      if (q.isNotEmpty &&
          !(d.documentNumber ?? '').toLowerCase().contains(q) &&
          !d.vehicleNumber.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();
    return _page(filtered, page, size);
  }

  VehicleDocument _from(int id, DocumentInput i, String vehicleNumber) =>
      VehicleDocument(
        id: id,
        vehicleId: i.vehicleId,
        vehicleNumber: vehicleNumber,
        type: i.type,
        title: i.title,
        documentNumber: i.documentNumber,
        issueDate: i.issueDate,
        expiryDate: i.expiryDate,
        expiryStatus: i.expiryDate == null
            ? ExpiryStatus.noExpiry
            : ExpiryStatus.valid,
        daysRemaining: null,
        notes: i.notes,
      );

  @override
  Future<VehicleDocument> create(DocumentInput input) async {
    if (saveError != null) throw saveError!;
    created.add(input);
    final document = _from(_nextId++, input, 'AB 12345');
    documents.add(document);
    return document;
  }

  @override
  Future<VehicleDocument> update(int id, DocumentInput input) async {
    if (saveError != null) throw saveError!;
    final index = documents.indexWhere((d) => d.id == id);
    final before = documents[index];
    final updated = _from(id, input, before.vehicleNumber);
    // Like the server, editing a document keeps its file.
    documents[index] = VehicleDocument(
      id: updated.id,
      vehicleId: updated.vehicleId,
      vehicleNumber: updated.vehicleNumber,
      type: updated.type,
      title: updated.title,
      documentNumber: updated.documentNumber,
      issueDate: updated.issueDate,
      expiryDate: updated.expiryDate,
      expiryStatus: updated.expiryStatus,
      daysRemaining: updated.daysRemaining,
      notes: updated.notes,
      fileName: before.fileName,
      fileContentType: before.fileContentType,
      fileSize: before.fileSize,
    );
    return documents[index];
  }

  @override
  Future<void> delete(int id) async {
    if (deleteError != null) throw deleteError!;
    documents.removeWhere((d) => d.id == id);
  }

  /// When set, [uploadFile] fails with it (the document itself stays saved).
  ApiException? uploadError;
  ApiException? downloadError;

  @override
  Future<VehicleDocument> uploadFile(
    int id, {
    required String filename,
    required List<int> bytes,
  }) async {
    if (uploadError != null) throw uploadError!;
    uploaded.add((id: id, filename: filename, length: bytes.length));
    fileBytes[id] = Uint8List.fromList(bytes);
    final index = documents.indexWhere((d) => d.id == id);
    final d = documents[index];
    documents[index] = VehicleDocument(
      id: d.id,
      vehicleId: d.vehicleId,
      vehicleNumber: d.vehicleNumber,
      type: d.type,
      title: d.title,
      documentNumber: d.documentNumber,
      issueDate: d.issueDate,
      expiryDate: d.expiryDate,
      expiryStatus: d.expiryStatus,
      daysRemaining: d.daysRemaining,
      notes: d.notes,
      fileName: filename,
      fileContentType: filename.toLowerCase().endsWith('.pdf')
          ? 'application/pdf'
          : 'image/png',
      fileSize: bytes.length,
    );
    return documents[index];
  }

  @override
  Future<Uint8List> downloadFile(int id) async {
    if (downloadError != null) throw downloadError!;
    return fileBytes[id] ?? Uint8List.fromList([1, 2, 3]);
  }

  @override
  Future<void> deleteFile(int id) async {
    filesDeleted.add(id);
    fileBytes.remove(id);
    final index = documents.indexWhere((d) => d.id == id);
    final d = documents[index];
    documents[index] = VehicleDocument(
      id: d.id,
      vehicleId: d.vehicleId,
      vehicleNumber: d.vehicleNumber,
      type: d.type,
      title: d.title,
      documentNumber: d.documentNumber,
      issueDate: d.issueDate,
      expiryDate: d.expiryDate,
      expiryStatus: d.expiryStatus,
      daysRemaining: d.daysRemaining,
      notes: d.notes,
    );
  }
}

class FakeMaintenanceRepository
    with FakeControls
    implements MaintenanceRepository {
  FakeMaintenanceRepository([List<MaintenanceRecord> seed = const []])
    : records = List.of(seed);

  final List<MaintenanceRecord> records;
  final List<Map<String, Object?>> queries = [];
  final List<MaintenanceInput> created = [];
  final List<MaintenanceInput> updated = [];
  int _nextId = 500;

  @override
  Future<PageResult<MaintenanceRecord>> list({
    int? vehicleId,
    MaintenanceStatus? status,
    MaintenanceType? type,
    bool? overdue,
    String? query,
    int page = 0,
    int size = 20,
    String? sort,
  }) async {
    queries.add({
      'vehicleId': vehicleId,
      'status': status,
      'type': type,
      'overdue': overdue,
      'query': query,
      'sort': sort,
      'page': page,
    });
    await beforeList();
    final q = (query ?? '').trim().toLowerCase();
    final filtered = records.where((r) {
      if (vehicleId != null && r.vehicleId != vehicleId) return false;
      if (status != null && r.status != status) return false;
      if (type != null && r.type != type) return false;
      if (overdue != null && r.overdue != overdue) return false;
      if (q.isNotEmpty &&
          !r.description.toLowerCase().contains(q) &&
          !r.vehicleNumber.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();
    return _page(filtered, page, size);
  }

  MaintenanceRecord _from(int id, MaintenanceInput i, String vehicleNumber) =>
      MaintenanceRecord(
        id: id,
        vehicleId: i.vehicleId,
        vehicleNumber: vehicleNumber,
        type: i.type,
        description: i.description,
        status: i.status,
        scheduledDate: i.scheduledDate,
        completedDate: i.completedDate,
        cost: i.cost,
        odometerKm: i.odometerKm,
        serviceProvider: i.serviceProvider,
        notes: i.notes,
        overdue: false,
      );

  @override
  Future<MaintenanceRecord> create(MaintenanceInput input) async {
    if (saveError != null) throw saveError!;
    created.add(input);
    final record = _from(_nextId++, input, 'AB 12345');
    records.add(record);
    return record;
  }

  @override
  Future<MaintenanceRecord> update(int id, MaintenanceInput input) async {
    if (saveError != null) throw saveError!;
    updated.add(input);
    final index = records.indexWhere((r) => r.id == id);
    records[index] = _from(id, input, records[index].vehicleNumber);
    return records[index];
  }

  @override
  Future<void> delete(int id) async {
    if (deleteError != null) throw deleteError!;
    records.removeWhere((r) => r.id == id);
  }
}

class FakeAssignmentRepository
    with FakeControls
    implements AssignmentRepository {
  FakeAssignmentRepository([List<Assignment> seed = const []])
    : assignments = List.of(seed);

  final List<Assignment> assignments;
  final List<Map<String, Object?>> queries = [];
  final List<({int vehicleId, int driverId, String? notes})> assigned = [];
  final List<int> ended = [];
  final List<({int vehicleId, int driverId, String? notes})> changed = [];
  int _nextId = 500;

  @override
  Future<PageResult<Assignment>> list({
    bool? active,
    int? vehicleId,
    int? driverId,
    String? query,
    int page = 0,
    int size = 20,
    String? sort,
  }) async {
    queries.add({
      'active': active,
      'vehicleId': vehicleId,
      'driverId': driverId,
      'query': query,
      'sort': sort,
      'page': page,
    });
    await beforeList();
    final q = (query ?? '').trim().toLowerCase();
    final filtered = assignments.where((a) {
      if (active != null && a.active != active) return false;
      if (vehicleId != null && a.vehicleId != vehicleId) return false;
      if (driverId != null && a.driverId != driverId) return false;
      if (q.isNotEmpty &&
          !a.vehicleNumber.toLowerCase().contains(q) &&
          !a.driverName.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();
    return _page(filtered, page, size);
  }

  @override
  Future<Assignment> assign({
    required int vehicleId,
    required int driverId,
    String? notes,
  }) async {
    if (saveError != null) throw saveError!;
    assigned.add((vehicleId: vehicleId, driverId: driverId, notes: notes));
    final a = sampleAssignment(
      id: _nextId++,
      vehicleId: vehicleId,
      driverId: driverId,
    );
    assignments.add(a);
    return a;
  }

  @override
  Future<Assignment> change({
    required int vehicleId,
    required int driverId,
    String? notes,
  }) async {
    if (saveError != null) throw saveError!;
    changed.add((vehicleId: vehicleId, driverId: driverId, notes: notes));
    final index = assignments.indexWhere(
      (a) => a.vehicleId == vehicleId && a.active,
    );
    final old = assignments[index];
    assignments[index] = sampleAssignment(
      id: old.id,
      vehicleId: old.vehicleId,
      vehicleNumber: old.vehicleNumber,
      driverId: old.driverId,
      driverName: old.driverName,
      active: false,
    );
    final created = sampleAssignment(
      id: _nextId++,
      vehicleId: vehicleId,
      vehicleNumber: old.vehicleNumber,
      driverId: driverId,
      driverName: 'Driver $driverId',
    );
    assignments.add(created);
    return created;
  }

  @override
  Future<Assignment> end(int id) async {
    if (saveError != null) throw saveError!;
    ended.add(id);
    final index = assignments.indexWhere((a) => a.id == id);
    final old = assignments[index];
    assignments[index] = sampleAssignment(
      id: old.id,
      vehicleId: old.vehicleId,
      vehicleNumber: old.vehicleNumber,
      driverId: old.driverId,
      driverName: old.driverName,
      active: false,
    );
    return assignments[index];
  }
}

class FakeDashboardRepository implements DashboardRepository {
  FakeDashboardRepository({Dashboard? dashboard, List<ExpiryItem>? expiries})
    : dashboard_ = dashboard ?? sampleDashboard(),
      expiryItems = expiries ?? [sampleExpiry()];

  Dashboard dashboard_;
  List<ExpiryItem> expiryItems;
  Completer<void>? gate;
  ApiException? error;
  int dashboardCalls = 0;
  final List<({int? days, ExpiryStatus? status})> expiryQueries = [];

  @override
  Future<Dashboard> dashboard() async {
    dashboardCalls++;
    if (gate != null) await gate!.future;
    if (error != null) throw error!;
    return dashboard_;
  }

  @override
  Future<List<ExpiryItem>> expiries({int? days, ExpiryStatus? status}) async {
    expiryQueries.add((days: days, status: status));
    if (gate != null) await gate!.future;
    if (error != null) throw error!;
    return [
      for (final i in expiryItems)
        if (status == null || i.status == status) i,
    ];
  }
}

/// Stands in for the browser's file chooser, viewer and downloader.
class FakeFileAccess implements FileAccess {
  /// What the next [pick] returns (null = the user cancels).
  PickedFile? next;
  int picks = 0;
  final List<({String name, String type, int length})> viewed = [];
  final List<({String name, String type, int length})> saved = [];

  @override
  Future<PickedFile?> pick() async {
    picks++;
    return next;
  }

  @override
  Future<void> view(
    String filename,
    String contentType,
    Uint8List bytes,
  ) async {
    viewed.add((name: filename, type: contentType, length: bytes.length));
  }

  @override
  Future<void> save(
    String filename,
    String contentType,
    Uint8List bytes,
  ) async {
    saved.add((name: filename, type: contentType, length: bytes.length));
  }
}

/// All the fakes behind the fleet screens, plus the [FleetServices] built from them.
class FakeFleet {
  FakeFleet({
    FakeDriverRepository? drivers,
    FakeDocumentRepository? documents,
    FakeMaintenanceRepository? maintenance,
    FakeAssignmentRepository? assignments,
    FakeDashboardRepository? dashboard,
    FakeFileAccess? files,
    required this.vehicles,
  }) : drivers = drivers ?? FakeDriverRepository(),
       documents = documents ?? FakeDocumentRepository(),
       maintenance = maintenance ?? FakeMaintenanceRepository(),
       assignments = assignments ?? FakeAssignmentRepository(),
       dashboard = dashboard ?? FakeDashboardRepository(),
       files = files ?? FakeFileAccess();

  final FakeDriverRepository drivers;
  final FakeDocumentRepository documents;
  final FakeMaintenanceRepository maintenance;
  final FakeAssignmentRepository assignments;
  final FakeDashboardRepository dashboard;
  final FakeVehicleRepository vehicles;
  final FakeFileAccess files;

  FleetServices get services => FleetServices(
    drivers: drivers,
    documents: documents,
    maintenance: maintenance,
    assignments: assignments,
    dashboard: dashboard,
    vehicles: vehicles,
    files: files,
  );
}

const networkError = _networkDown;
