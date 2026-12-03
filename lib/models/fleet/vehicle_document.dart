import 'expiry_status.dart';

enum DocumentType {
  registration('Registration'),
  insurance('Insurance'),
  taxToken('Tax token'),
  fitnessCertificate('Fitness certificate'),
  permit('Permit'),
  other('Other');

  const DocumentType(this.label);
  final String label;
}

class VehicleDocument {
  const VehicleDocument({
    required this.id,
    required this.vehicleId,
    required this.vehicleNumber,
    required this.type,
    required this.title,
    required this.documentNumber,
    required this.issueDate,
    required this.expiryDate,
    required this.expiryStatus,
    required this.daysRemaining,
    required this.notes,
    this.fileName,
    this.fileContentType,
    this.fileSize,
  });

  final int id;
  final int vehicleId;
  final String vehicleNumber;
  final DocumentType type;
  final String? title;
  final String? documentNumber;
  final DateTime? issueDate;
  final DateTime? expiryDate;
  final ExpiryStatus expiryStatus;
  final int? daysRemaining;
  final String? notes;

  /// The attached file, if any (PDF, PNG or JPEG).
  final String? fileName;
  final String? fileContentType;
  final int? fileSize;

  bool get hasFile => fileName != null;

  /// What to call it in a list: the title when there is one, else the type.
  String get displayTitle => title ?? type.label;
}

class DocumentInput {
  const DocumentInput({
    required this.vehicleId,
    required this.type,
    required this.title,
    required this.documentNumber,
    required this.issueDate,
    required this.expiryDate,
    required this.notes,
  });

  final int vehicleId;
  final DocumentType type;
  final String? title;
  final String? documentNumber;
  final DateTime? issueDate;
  final DateTime? expiryDate;
  final String? notes;
}
