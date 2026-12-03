import '../models/fleet/maintenance_record.dart';
import '../models/fleet/page_result.dart';

abstract class MaintenanceRepository {
  Future<PageResult<MaintenanceRecord>> list({
    int? vehicleId,
    MaintenanceStatus? status,
    MaintenanceType? type,
    bool? overdue,
    String? query,
    int page = 0,
    int size = 20,
    String? sort,
  });

  Future<MaintenanceRecord> create(MaintenanceInput input);

  Future<MaintenanceRecord> update(int id, MaintenanceInput input);

  Future<void> delete(int id);
}
