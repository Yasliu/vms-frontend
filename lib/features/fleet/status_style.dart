import 'package:material_ui/material_ui.dart';

import '../../core/format/dates.dart';
import '../../core/theme/app_tokens.dart';
import '../../models/fleet/driver.dart';
import '../../models/fleet/expiry_status.dart';
import '../../models/fleet/maintenance_record.dart';

/// Colours and wording for the statuses of the fleet screens, in one place.

Color driverStatusColor(DriverStatus status) => switch (status) {
  DriverStatus.active => AppColors.success,
  DriverStatus.onLeave => AppColors.warning,
  DriverStatus.inactive => AppColors.neutral,
};

Color maintenanceStatusColor(MaintenanceStatus status) => switch (status) {
  MaintenanceStatus.scheduled => AppColors.info,
  MaintenanceStatus.inProgress => AppColors.warning,
  MaintenanceStatus.completed => AppColors.success,
  MaintenanceStatus.cancelled => AppColors.neutral,
};

Color expiryColor(ExpiryStatus status) => switch (status) {
  ExpiryStatus.expired => AppColors.danger,
  ExpiryStatus.expiringSoon => AppColors.warning,
  ExpiryStatus.valid => AppColors.success,
  ExpiryStatus.noExpiry => AppColors.neutral,
};

/// "Expired 3 days ago" / "Expires in 9 days" / "Valid until 02 Dec 2027" / "No expiry".
String expiryLabel(ExpiryStatus status, int? daysRemaining, DateTime? date) {
  switch (status) {
    case ExpiryStatus.expired:
    case ExpiryStatus.expiringSoon:
      return daysRemaining == null
          ? status.label
          : describeDaysRemaining(daysRemaining);
    case ExpiryStatus.valid:
      return date == null ? 'Valid' : 'Valid until ${displayDate(date)}';
    case ExpiryStatus.noExpiry:
      return 'No expiry';
  }
}
