import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'file_access.dart';

FileAccess createFileAccess() => _BrowserFileAccess();

class _BrowserFileAccess implements FileAccess {
  @override
  Future<PickedFile?> pick() {
    final completer = Completer<PickedFile?>();
    final input = web.HTMLInputElement()
      ..type = 'file'
      ..accept = '.pdf,.png,.jpg,.jpeg,application/pdf,image/png,image/jpeg';

    input.addEventListener(
      'change',
      ((web.Event _) async {
        final file = input.files?.item(0);
        if (file == null) {
          if (!completer.isCompleted) completer.complete(null);
          return;
        }
        final buffer = await file.arrayBuffer().toDart;
        if (!completer.isCompleted) {
          completer.complete(
            PickedFile(name: file.name, bytes: buffer.toDart.asUint8List()),
          );
        }
      }).toJS,
    );
    // Fired by current browsers when the chooser is closed without a choice.
    input.addEventListener(
      'cancel',
      ((web.Event _) {
        if (!completer.isCompleted) completer.complete(null);
      }).toJS,
    );
    input.click();
    return completer.future;
  }

  String _urlFor(String contentType, Uint8List bytes) {
    final blob = web.Blob(
      [bytes.toJS].toJS,
      web.BlobPropertyBag(type: contentType),
    );
    return web.URL.createObjectURL(blob);
  }

  @override
  Future<void> view(
    String filename,
    String contentType,
    Uint8List bytes,
  ) async {
    final url = _urlFor(contentType, bytes);
    final link = web.HTMLAnchorElement()
      ..href = url
      ..target = '_blank'
      ..rel = 'noopener';
    link.click();
    // Give the new tab time to read it before the address is released.
    Timer(const Duration(minutes: 1), () => web.URL.revokeObjectURL(url));
  }

  @override
  Future<void> save(
    String filename,
    String contentType,
    Uint8List bytes,
  ) async {
    final url = _urlFor(contentType, bytes);
    final link = web.HTMLAnchorElement()
      ..href = url
      ..download = filename;
    link.click();
    Timer(const Duration(seconds: 10), () => web.URL.revokeObjectURL(url));
  }
}
