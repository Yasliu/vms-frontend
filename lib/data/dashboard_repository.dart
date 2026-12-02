import '../models/fleet/dashboard.dart';
import '../models/fleet/expiry_item.dart';
import '../models/fleet/expiry_status.dart';

abstract class DashboardRepository {
  Future<Dashboard> dashboard();

  /// Everything expired or expiring within [days] (the server default when
  /// null), most urgent first. [status] limits it to expired or expiring soon.
  Future<List<ExpiryItem>> expiries({int? days, ExpiryStatus? status});
}
