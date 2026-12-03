import '../core/format/dates.dart';
import '../core/network/api_client.dart';
import '../core/network/api_exception.dart';
import '../core/network/json_reader.dart';
import '../models/fleet/maintenance_record.dart';
import '../models/fleet/page_result.dart';
import 'fleet_api_support.dart';
import 'fleet_error_mapper.dart';
import 'maintenance_repository.dart';

/// `/api/v1/maintenance`
class ApiMaintenanceRepository implements MaintenanceRepository {
  ApiMaintenanceRepository(this._api);

  final ApiClient _api;

  static const _path = '/api/v1/maintenance';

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
  }) async => readPage(
    await _api.get(
      _path,
      query: queryOf({
        'vehicleId': vehicleId,
        'status': status == null ? null : apiName(status),
        'type': type == null ? null : apiName(type),
        'overdue': overdue,
        'q': query?.trim(),
        'page': page,
        'size': size,
        'sort': sort,
      }),
    ),
    _from,
  );

  @override
  Future<MaintenanceRecord> create(MaintenanceInput input) async {
    try {
      return _from(JsonObject.of(await _api.post(_path, _body(input))));
    } on ApiException catch (e) {
      throw FleetErrorMapper.forSave(e);
    }
  }

  @override
  Future<MaintenanceRecord> update(int id, MaintenanceInput input) async {
    try {
      return _from(JsonObject.of(await _api.put('$_path/$id', _body(input))));
    } on ApiException catch (e) {
      throw FleetErrorMapper.forSave(e);
    }
  }

  @override
  Future<void> delete(int id) async {
    try {
      await _api.delete('$_path/$id');
    } on ApiException catch (e) {
      throw FleetErrorMapper.forAction(e);
    }
  }

  Map<String, Object?> _body(MaintenanceInput i) => {
    'vehicleId': i.vehicleId,
    'type': apiName(i.type),
    'description': i.description,
    'status': apiName(i.status),
    'scheduledDate': apiDate(i.scheduledDate),
    'completedDate': i.completedDate == null ? null : apiDate(i.completedDate!),
    'cost': i.cost,
    'odometerKm': i.odometerKm,
    'serviceProvider': i.serviceProvider,
    'notes': i.notes,
  };

  static MaintenanceRecord _from(JsonObject j) => MaintenanceRecord(
    id: j.integer('id'),
    vehicleId: j.integer('vehicleId'),
    vehicleNumber: j.string('vehicleNumber'),
    type: j.enumeration('type', MaintenanceType.values),
    description: j.string('description'),
    status: j.enumeration('status', MaintenanceStatus.values),
    scheduledDate: j.date('scheduledDate'),
    completedDate: j.dateOrNull('completedDate'),
    cost: j.decimalOrNull('cost'),
    odometerKm: j.integerOrNull('odometerKm'),
    serviceProvider: j.stringOrNull('serviceProvider'),
    notes: j.stringOrNull('notes'),
    overdue: j.boolean('overdue'),
  );

  /// Exposed so the dashboard repository parses upcoming maintenance the same way.
  static MaintenanceRecord parse(JsonObject j) => _from(j);
}
