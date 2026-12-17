import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

import 'pdf_engine_bridge.dart';

typedef StudioClipboardData = ({String extension, Uint8List bytes});
const _maxBytes = 12 * 1024 * 1024;

/// Recognize copied SVG markup and self-contained image data URLs only.
/// Do not download remote image links or interpret arbitrary clipboard text.
StudioClipboardData? decodeStudioClipboardText(String text) {
  final value = text.trim();
  if (value.isEmpty || value.length > _maxBytes * 2) return null;
  if (value.startsWith('<svg') || (value.startsWith('<?xml') && value.contains('<svg'))) {
    final bytes = Uint8List.fromList(utf8.encode(value));
    return bytes.length <= _maxBytes ? (extension: '.svg', bytes: bytes) : null;
  }
  String source = value;
  if (!source.startsWith('data:image/')) {
    final match = RegExp(r'''<img\b[^>]*\bsrc\s*=\s*["'](data:image/[^"']+)["']''',
      caseSensitive: false).firstMatch(value);
    if (match == null) return null;
    source = match.group(1)!;
  }
  try {
    final data = UriData.parse(source);
    final ext = switch (data.mimeType.toLowerCase()) {
      'image/png' => '.png',
      'image/jpeg' || 'image/jpg' => '.jpg',
      'image/svg+xml' => '.svg',
      _ => null,
    };
    if (ext == null) return null;
    final bytes = data.contentAsBytes();
    if (bytes.isEmpty || bytes.length > _maxBytes) return null;
    if (ext == '.png' && (bytes.length < 8 ||
        !listEquals(bytes.sublist(0, 8), const [137,80,78,71,13,10,26,10]))) return null;
    if (ext == '.jpg' && (bytes.length < 3 || bytes[0] != 255 || bytes[1] != 216 || bytes[2] != 255)) return null;
    if (ext == '.svg' && !utf8.decode(bytes).contains('<svg')) return null;
    return (extension: ext, bytes: bytes);
  } catch (_) { return null; }
}

Future<String?> readStudioClipboardImage(PdfEngineBridge engine) async {
  PlatformException? nativeError;
  try {
    final path = await engine.pasteImage();
    if (path != null) return path;
  } on PlatformException catch (e) { nativeError = e; }
  final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
  if (text != null) {
    final data = await compute(decodeStudioClipboardText, text);
    if (data != null) {
      final temp = await getTemporaryDirectory();
      final file = File(p.join(temp.path, 'studio-paste-${DateTime.now().microsecondsSinceEpoch}${data.extension}'));
      await file.writeAsBytes(data.bytes, flush: true);
      return file.path;
    }
  }
  if (nativeError != null) throw nativeError;
  return null;
}
