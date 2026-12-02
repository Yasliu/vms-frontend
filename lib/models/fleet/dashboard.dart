import 'expiry_item.dart';
import 'maintenance_record.dart';

class DashboardVehicles {
  const DashboardVehicles({
    required this.total,
    required this.active,
    required this.inactive,
    required this.underMaintenance,
    required this.assigned,
    required this.available,
  });

  final int total;
  final int active;
  final int inactive;
  final int underMaintenance;
  final int assigned;
  final int available;
}

class DashboardDrivers {
  const DashboardDrivers({
    required this.total,
    required this.active,
    required this.onLeave,
    required this.inactive,
    required this.assigned,
    required this.available,
  });

  final int total;
  final int active;
  final int onLeave;
  final int inactive;
  final int assigned;
  final int available;
}

class DashboardDocuments {
  const DashboardDocuments({
    required this.total,
    required this.expired,
    required this.expiringSoon,
  });

  final int total;
  final int expired;
  final int expiringSoon;
}

class DashboardLicenses {
  const DashboardLicenses({required this.expired, required this.expiringSoon});

  final int expired;
  final int expiringSoon;
}

class DashboardMaintenance {
  const DashboardMaintenance({
    required this.scheduled,
    required this.inProgress,
    required this.overdue,
    required this.completedLast30Days,
    required this.costLast30Days,
  });

  final int scheduled;
  final int inProgress;
  final int overdue;
  final int completedLast30Days;
  final double costLast30Days;
}

/// Key fleet statistics for the dashboard.
class Dashboard {
  const Dashboard({
    required this.vehicles,
    required this.drivers,
    required this.documents,
    required this.licenses,
    required this.maintenance,
    required this.expiryWarningDays,
    required this.vehiclesByType,
    required this.upcomingExpiries,
    required this.upcomingMaintenance,
  });

  final DashboardVehicles vehicles;
  final DashboardDrivers drivers;
  final DashboardDocuments documents;
  final DashboardLicenses licenses;
  final DashboardMaintenance maintenance;
  final int expiryWarningDays;
  final Map<String, int> vehiclesByType;
  final List<ExpiryItem> upcomingExpiries;
  final List<MaintenanceRecord> upcomingMaintenance;

  /// Things that need someone's attention today.
  int get attentionCount =>
      documents.expired +
      documents.expiringSoon +
      licenses.expired +
      licenses.expiringSoon +
      maintenance.overdue;
}
