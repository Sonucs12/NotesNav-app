import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/core/utils/file_size.dart';

void main() {
  test('file sizes preserve existing display formats', () {
    expect(formatFileSize(100), '100 B');
    expect(formatFileSize(1536), '1.5 KB');
    expect(formatFileSize(2048, kbDecimals: 0, showBytes: false), '2 KB');
    expect(formatFileSize(1024 * 1024), '1.0 MB');
    expect(formatFileSize(1024 * 1024 * 1024, allowGb: true), '1.00 GB');
    expect(formatMegabytes(1024 * 1024), '1.0');
  });
}
