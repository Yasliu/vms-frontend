import 'expiry_status.dart';

enum ExpiryKind { vehicleDocument, driverLicense }

/// One thing that is expired or about to expire: a vehicle document or a
/// driver's licence. [subjectId] is the vehicle id for documents and the driver
/// id for licences.
class ExpiryItem {
  const ExpiryItem({
    required this.kind,
    required this.itemId,
    required this.title,
    required this.subject,
    required this.subjectId,
    required this.expiryDate,
    required this.daysRemaining,
    required this.status,
  });

  final ExpiryKind kind;
  final int itemId;
  final String title;
  final String subject;
  final int subjectId;
  final DateTime expiryDate;
  final int daysRemaining;
  final ExpiryStatus status;
}
