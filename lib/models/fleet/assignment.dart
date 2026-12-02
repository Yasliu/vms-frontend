class Assignment {
  const Assignment({
    required this.id,
    required this.vehicleId,
    required this.vehicleNumber,
    required this.driverId,
    required this.driverName,
    required this.assignedAt,
    required this.unassignedAt,
    required this.active,
    required this.notes,
  });

  final int id;
  final int vehicleId;
  final String vehicleNumber;
  final int driverId;
  final String driverName;
  final DateTime assignedAt;
  final DateTime? unassignedAt;
  final bool active;
  final String? notes;
}
