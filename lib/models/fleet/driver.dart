import 'expiry_status.dart';

enum DriverStatus {
  active('Active'),
  onLeave('On leave'),
  inactive('Inactive');

  const DriverStatus(this.label);
  final String label;
}

class Driver {
  const Driver({
    required this.id,
    required this.fullName,
    required this.phone,
    required this.email,
    required this.licenseNumber,
    required this.licenseExpiryDate,
    required this.licenseStatus,
    required this.licenseDaysRemaining,
    required this.status,
    required this.currentVehicleId,
    required this.currentVehicleNumber,
  });

  final int id;
  final String fullName;
  final String? phone;
  final String? email;
  final String licenseNumber;
  final DateTime licenseExpiryDate;
  final ExpiryStatus licenseStatus;
  final int? licenseDaysRemaining;
  final DriverStatus status;

  /// Set while the driver has an active assignment.
  final int? currentVehicleId;
  final String? currentVehicleNumber;

  bool get isAssigned => currentVehicleId != null;
}

class DriverInput {
  const DriverInput({
    required this.fullName,
    required this.phone,
    required this.email,
    required this.licenseNumber,
    required this.licenseExpiryDate,
    required this.status,
  });

  final String fullName;
  final String? phone;
  final String? email;
  final String licenseNumber;
  final DateTime licenseExpiryDate;
  final DriverStatus status;
}
