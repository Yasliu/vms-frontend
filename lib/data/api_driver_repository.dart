import '../core/format/dates.dart';
import '../core/network/api_client.dart';
import '../core/network/api_exception.dart';
import '../core/network/json_reader.dart';
import '../models/fleet/driver.dart';
import '../models/fleet/expiry_status.dart';
import '../models/fleet/page_result.dart';
import 'driver_repository.dart';
import 'fleet_api_support.dart';
import 'fleet_error_mapper.dart';

/// `/api/v1/drivers`
class ApiDriverRepository implements DriverRepository {
  ApiDriverRepository(this._api);

  final ApiClient _api;

  static const _path = '/api/v1/drivers';

  @override
  Future<PageResult<Driver>> list({
    String? query,
    DriverStatus? status,
    ExpiryStatus? licenseStatus,
    bool? assigned,
    int page = 0,
    int size = 20,
    String? sort,
  }) async => readPage(
    await _api.get(
      _path,
      query: queryOf({
        'q': query?.trim(),
        'status': status == null ? null : apiName(status),
        'licenseStatus': licenseStatus == null ? null : apiName(licenseStatus),
        'assigned': assigned,
        'page': page,
        'size': size,
        'sort': sort,
      }),
    ),
    _from,
  );

  @override
  Future<List<Driver>> fetchAvailable() async {
    final drivers = await readAllPages(_api, _path, {
      'status': 'ACTIVE',
      'assigned': 'false',
    }, _from);
    // The server refuses a driver whose licence has expired, so do not offer one.
    return [
      for (final d in drivers)
        if (d.licenseStatus != ExpiryStatus.expired) d,
    ];
  }

  @override
  Future<Driver> create(DriverInput input) async {
    try {
      return _from(JsonObject.of(await _api.post(_path, _body(input))));
    } on ApiException catch (e) {
      throw FleetErrorMapper.forSave(e);
    }
  }

  @override
  Future<Driver> update(int id, DriverInput input) async {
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

  Map<String, Object?> _body(DriverInput i) => {
    'fullName': i.fullName,
    'phone': i.phone,
    'email': i.email,
    'licenseNumber': i.licenseNumber,
    'licenseExpiryDate': apiDate(i.licenseExpiryDate),
    'status': apiName(i.status),
  };

  static Driver _from(JsonObject j) => Driver(
    id: j.integer('id'),
    fullName: j.string('fullName'),
    phone: j.stringOrNull('phone'),
    email: j.stringOrNull('email'),
    licenseNumber: j.string('licenseNumber'),
    licenseExpiryDate: j.date('licenseExpiryDate'),
    licenseStatus: j.enumeration('licenseStatus', ExpiryStatus.values),
    licenseDaysRemaining: j.integerOrNull('licenseDaysRemaining'),
    status: j.enumeration('status', DriverStatus.values),
    currentVehicleId: j.integerOrNull('currentVehicleId'),
    currentVehicleNumber: j.stringOrNull('currentVehicleNumber'),
  );
}
