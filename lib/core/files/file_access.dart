import 'dart:typed_data';

import 'file_access_stub.dart'
    if (dart.library.js_interop) 'file_access_web.dart'
    as impl;

/// A file the user chose.
class PickedFile {
  const PickedFile({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

/// The three things the app does with files on the user's machine. It is an
/// interface so screens never touch the browser directly and tests can fake it.
abstract class FileAccess {
  /// Opens the system file chooser. Returns null when the user cancels.
  Future<PickedFile?> pick();

  /// Shows [bytes] in a new browser tab (PDFs and images display there).
  Future<void> view(String filename, String contentType, Uint8List bytes);

  /// Saves [bytes] to the user's downloads folder as [filename].
  Future<void> save(String filename, String contentType, Uint8List bytes);
}

/// The real implementation for the platform the app runs on.
FileAccess createFileAccess() => impl.createFileAccess();
