import 'dart:typed_data';

import '../core/format/dates.dart';
import '../core/network/api_client.dart';
import '../core/network/api_exception.dart';
import '../core/network/json_reader.dart';
import '../models/fleet/expiry_status.dart';
import '../models/fleet/page_result.dart';
import '../models/fleet/vehicle_document.dart';
import 'document_repository.dart';
import 'fleet_api_support.dart';
import 'fleet_error_mapper.dart';

/// `/api/v1/documents`
class ApiDocumentRepository implements DocumentRepository {
  ApiDocumentRepository(this._api);

  final ApiClient _api;

  static const _path = '/api/v1/documents';

  @override
  Future<PageResult<VehicleDocument>> list({
    int? vehicleId,
    DocumentType? type,
    ExpiryStatus? expiryStatus,
    String? query,
    int page = 0,
    int size = 20,
    String? sort,
  }) async => readPage(
    await _api.get(
      _path,
      query: queryOf({
        'vehicleId': vehicleId,
        'type': type == null ? null : apiName(type),
        'expiryStatus': expiryStatus == null ? null : apiName(expiryStatus),
        'q': query?.trim(),
        'page': page,
        'size': size,
        'sort': sort,
      }),
    ),
    _from,
  );

  @override
  Future<VehicleDocument> create(DocumentInput input) async {
    try {
      return _from(JsonObject.of(await _api.post(_path, _body(input))));
    } on ApiException catch (e) {
      throw FleetErrorMapper.forSave(e);
    }
  }

  @override
  Future<VehicleDocument> update(int id, DocumentInput input) async {
    try {
      return _from(JsonObject.of(await _api.put('$_path/$id', _body(input))));
    } on ApiException catch (e) {
      throw FleetErrorMapper.forSave(e);
    }
  }

  @override
  Future<void> delete(int id) async {
    try {
      await _api.delete('$_path/$id');
    } on ApiException catch (e) {
      throw FleetErrorMapper.forAction(e);
    }
  }

  @override
  Future<VehicleDocument> uploadFile(
    int id, {
    required String filename,
    required List<int> bytes,
  }) async {
    try {
      return _from(
        JsonObject.of(
          await _api.postFile(
            '$_path/$id/file',
            field: 'file',
            filename: filename,
            bytes: bytes,
          ),
        ),
      );
    } on ApiException catch (e) {
      throw FleetErrorMapper.forUpload(e);
    }
  }

  @override
  Future<Uint8List> downloadFile(int id) async {
    try {
      return await _api.getBytes('$_path/$id/file');
    } on ApiException catch (e) {
      throw FleetErrorMapper.forAction(e);
    }
  }

  @override
  Future<void> deleteFile(int id) async {
    try {
      await _api.delete('$_path/$id/file');
    } on ApiException catch (e) {
      throw FleetErrorMapper.forAction(e);
    }
  }

  Map<String, Object?> _body(DocumentInput i) => {
    'vehicleId': i.vehicleId,
    'type': apiName(i.type),
    'title': i.title,
    'documentNumber': i.documentNumber,
    'issueDate': i.issueDate == null ? null : apiDate(i.issueDate!),
    'expiryDate': i.expiryDate == null ? null : apiDate(i.expiryDate!),
    'notes': i.notes,
  };

  static VehicleDocument _from(JsonObject j) => VehicleDocument(
    id: j.integer('id'),
    vehicleId: j.integer('vehicleId'),
    vehicleNumber: j.string('vehicleNumber'),
    type: j.enumeration('type', DocumentType.values),
    title: j.stringOrNull('title'),
    documentNumber: j.stringOrNull('documentNumber'),
    issueDate: j.dateOrNull('issueDate'),
    expiryDate: j.dateOrNull('expiryDate'),
    expiryStatus: j.enumeration('expiryStatus', ExpiryStatus.values),
    daysRemaining: j.integerOrNull('daysRemaining'),
    notes: j.stringOrNull('notes'),
    fileName: j.stringOrNull('fileName'),
    fileContentType: j.stringOrNull('fileContentType'),
    fileSize: j.integerOrNull('fileSize'),
  );
}
