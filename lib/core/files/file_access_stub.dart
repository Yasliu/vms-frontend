import 'dart:typed_data';

import 'file_access.dart';

/// Used where there is no browser (for example in unit tests): nothing is picked
/// and viewing or saving does nothing.
FileAccess createFileAccess() => _NoFileAccess();

class _NoFileAccess implements FileAccess {
  @override
  Future<PickedFile?> pick() async => null;

  @override
  Future<void> save(
    String filename,
    String contentType,
    Uint8List bytes,
  ) async {}

  @override
  Future<void> view(
    String filename,
    String contentType,
    Uint8List bytes,
  ) async {}
}
