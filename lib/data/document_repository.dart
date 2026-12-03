import 'dart:typed_data';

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
    String? sort,
  });

  Future<VehicleDocument> create(DocumentInput input);

  Future<VehicleDocument> update(int id, DocumentInput input);

  Future<void> delete(int id);

  /// Attaches (or replaces) the document's file. The server accepts PDF, PNG
  /// and JPEG up to 5 MB and decides the type from the bytes.
  Future<VehicleDocument> uploadFile(
    int id, {
    required String filename,
    required List<int> bytes,
  });

  Future<Uint8List> downloadFile(int id);

  Future<void> deleteFile(int id);
}
