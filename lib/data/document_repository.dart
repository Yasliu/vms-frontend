import '../models/fleet/expiry_status.dart';
import '../models/fleet/page_result.dart';
import '../models/fleet/vehicle_document.dart';

abstract class DocumentRepository {
  Future<PageResult<VehicleDocument>> list({
    int? vehicleId,
    DocumentType? type,
    ExpiryStatus? expiryStatus,
    String? query,
    int page = 0,
    int size = 20,
  });

  Future<VehicleDocument> create(DocumentInput input);

  Future<VehicleDocument> update(int id, DocumentInput input);

  Future<void> delete(int id);
}
