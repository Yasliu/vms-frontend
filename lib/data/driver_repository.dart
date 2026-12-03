import '../models/fleet/driver.dart';
import '../models/fleet/expiry_status.dart';
import '../models/fleet/page_result.dart';

abstract class DriverRepository {
  Future<PageResult<Driver>> list({
    String? query,
    DriverStatus? status,
    ExpiryStatus? licenseStatus,
    bool? assigned,
    int page = 0,
    int size = 20,
    String? sort,
  });

  /// Drivers who can be given a vehicle: active, without a vehicle, and with
  /// a licence that has not expired.
  Future<List<Driver>> fetchAvailable();

  Future<Driver> create(DriverInput input);

  Future<Driver> update(int id, DriverInput input);

  Future<void> delete(int id);
}
