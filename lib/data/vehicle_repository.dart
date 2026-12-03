import '../models/fleet/page_result.dart';
import '../models/vehicle.dart';

/// Everything the app can do with vehicles. Implementations throw
/// `ApiException` on failure and never expose transport details.
abstract class VehicleRepository {
  /// Every vehicle (all pages). Used for pickers; the vehicle list itself
  /// uses [list] so searching, filtering, sorting and paging happen on the server.
  Future<List<Vehicle>> fetchAll();

  /// One page of vehicles. Unset filters are not sent. [sort] is
  /// `property,direction[,ignorecase]`, for example `vehicleNumber,asc`.
  Future<PageResult<Vehicle>> list({
    String? query,
    VehicleStatus? status,
    String? type,
    String? company,
    bool? assigned,
    String? sort,
    int page = 0,
    int size = 20,
  });

  /// Active vehicles that do not have a driver yet (candidates for assignment).
  Future<List<Vehicle>> fetchAvailable();

  Future<Vehicle> create(VehicleInput input);

  Future<Vehicle> update(int id, VehicleInput input);

  Future<void> delete(int id);
}
