import '../../models/fleet/expiry_status.dart';
import '../../models/fleet/maintenance_record.dart';

/// Optional starting filters for screens opened from the dashboard or the
/// expiry list.
class DriversArgs {
  const DriversArgs({this.query, this.licenseStatus});

  final String? query;
  final ExpiryStatus? licenseStatus;
}

class MaintenanceArgs {
  const MaintenanceArgs({this.status, this.overdue});

  final MaintenanceStatus? status;
  final bool? overdue;
}

/// For the documents screen: the starting expiry filter.
class DocumentsArgs {
  const DocumentsArgs({this.expiryStatus});

  final ExpiryStatus? expiryStatus;
}
