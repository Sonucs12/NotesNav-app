/// Shared byte-size formatting.
String formatFileSize(int bytes, {int kbDecimals = 1, bool showBytes = true,
  bool allowGb = false}) {
  if (showBytes && bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(kbDecimals)} KB';
  if (allowGb && bytes >= 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
  return '${formatMegabytes(bytes)} MB';
}

String formatMegabytes(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);
