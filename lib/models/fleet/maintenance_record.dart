enum MaintenanceType {
  routineService('Routine service'),
  repair('Repair'),
  inspection('Inspection'),
  tireChange('Tire change'),
  other('Other');

  const MaintenanceType(this.label);
  final String label;
}

enum MaintenanceStatus {
  scheduled('Scheduled'),
  inProgress('In progress'),
  completed('Completed'),
  cancelled('Cancelled');

  const MaintenanceStatus(this.label);
  final String label;

  /// Completed and cancelled records are history; the server refuses to change their status.
  bool get isFinal => this == completed || this == cancelled;
}

class MaintenanceRecord {
  const MaintenanceRecord({
    required this.id,
    required this.vehicleId,
    required this.vehicleNumber,
    required this.type,
    required this.description,
    required this.status,
    required this.scheduledDate,
    required this.completedDate,
    required this.cost,
    required this.odometerKm,
    required this.serviceProvider,
    required this.notes,
    required this.overdue,
  });

  final int id;
  final int vehicleId;
  final String vehicleNumber;
  final MaintenanceType type;
  final String description;
  final MaintenanceStatus status;
  final DateTime scheduledDate;
  final DateTime? completedDate;
  final double? cost;
  final int? odometerKm;
  final String? serviceProvider;
  final String? notes;

  /// Still scheduled although the scheduled date has passed.
  final bool overdue;
}

class MaintenanceInput {
  const MaintenanceInput({
    required this.vehicleId,
    required this.type,
    required this.description,
    required this.status,
    required this.scheduledDate,
    required this.completedDate,
    required this.cost,
    required this.odometerKm,
    required this.serviceProvider,
    required this.notes,
  });

  final int vehicleId;
  final MaintenanceType type;
  final String description;
  final MaintenanceStatus status;
  final DateTime scheduledDate;
  final DateTime? completedDate;
  final double? cost;
  final int? odometerKm;
  final String? serviceProvider;
  final String? notes;
}
