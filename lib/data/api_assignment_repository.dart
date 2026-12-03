import '../core/network/api_client.dart';
import '../core/network/api_exception.dart';
import '../core/network/json_reader.dart';
import '../models/fleet/assignment.dart';
import '../models/fleet/page_result.dart';
import 'assignment_repository.dart';
import 'fleet_api_support.dart';
import 'fleet_error_mapper.dart';

/// `/api/v1/assignments`
class ApiAssignmentRepository implements AssignmentRepository {
  ApiAssignmentRepository(this._api);

  final ApiClient _api;

  static const _path = '/api/v1/assignments';

  @override
  Future<PageResult<Assignment>> list({
    bool? active,
    int? vehicleId,
    int? driverId,
    String? query,
    int page = 0,
    int size = 20,
    String? sort,
  }) async => readPage(
    await _api.get(
      _path,
      query: queryOf({
        'active': active,
        'vehicleId': vehicleId,
        'driverId': driverId,
        'q': query?.trim(),
        'page': page,
        'size': size,
        'sort': sort,
      }),
    ),
    _from,
  );

  @override
  Future<Assignment> assign({
    required int vehicleId,
    required int driverId,
    String? notes,
  }) async {
    try {
      return _from(
        JsonObject.of(
          await _api.post(_path, {
            'vehicleId': vehicleId,
            'driverId': driverId,
            'notes': notes,
          }),
        ),
      );
    } on ApiException catch (e) {
      throw FleetErrorMapper.forSave(e);
    }
  }

  @override
  Future<Assignment> change({
    required int vehicleId,
    required int driverId,
    String? notes,
  }) async {
    try {
      return _from(
        JsonObject.of(
          await _api.post('$_path/change', {
            'vehicleId': vehicleId,
            'driverId': driverId,
            'notes': notes,
          }),
        ),
      );
    } on ApiException catch (e) {
      throw FleetErrorMapper.forSave(e);
    }
  }

  @override
  Future<Assignment> end(int id) async {
    try {
      return _from(JsonObject.of(await _api.post('$_path/$id/end', null)));
    } on ApiException catch (e) {
      throw FleetErrorMapper.forAction(e);
    }
  }

  static Assignment _from(JsonObject j) => Assignment(
    id: j.integer('id'),
    vehicleId: j.integer('vehicleId'),
    vehicleNumber: j.string('vehicleNumber'),
    driverId: j.integer('driverId'),
    driverName: j.string('driverName'),
    assignedAt: j.instant('assignedAt'),
    unassignedAt: j.instantOrNull('unassignedAt'),
    active: j.boolean('active'),
    notes: j.stringOrNull('notes'),
  );
}
