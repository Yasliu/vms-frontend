/// The largest document file the server accepts (5 MB).
const maxDocumentFileBytes = 5 * 1024 * 1024;

/// "950 B", "120 KB", "1.4 MB".
String describeBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  final mb = bytes / (1024 * 1024);
  return '${mb.toStringAsFixed(mb < 10 ? 1 : 0)} MB';
}
