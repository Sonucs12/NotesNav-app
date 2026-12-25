import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/studio_models.dart';

typedef EngineProgress = ({String step, double fraction});

class PdfEngineBridge {
  PdfEngineBridge() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'progress' && !_disposed && _generating) {
        final map = call.arguments as Map;
        final fraction = ((map['percent'] as num).toDouble() / 100).clamp(0.0, .98).toDouble();
        final previous = progress.value?.fraction ?? 0.0;
        progress.value = (step: map['step'].toString(), fraction: fraction < previous ? previous : fraction);
      }
    });
  }

  static const _channel = MethodChannel('notesnav/pdf_studio');
  final progress = ValueNotifier<EngineProgress?>(null);
  bool _disposed = false;
  bool _running = false;
  bool _generating = false;
  int _id = 0;

  Future<({Map<String, dynamic> data, Directory directory})> run(
      StudioMode mode, StudioDraft draft, String op, {bool mcp = false, int maxJsonLength = 1500000}) async {
    if (_disposed || _running) throw StateError('PDF engine is busy.');
    if (!Platform.isAndroid) throw StateError('Offline PDF Studio is available on Android.');
    if (draft.json.length > maxJsonLength.clamp(1, 8500000)) throw const FormatException('Document exceeds the PDF engine size limit.');
    _running = true;
    _generating = op == 'generate';
    Directory? dir;
    try {
      final temp = await getTemporaryDirectory();
      dir = await Directory(p.join(temp.path, 'pdf_studio_engine',
        '${DateTime.now().microsecondsSinceEpoch}-${_id++}')).create(recursive: true);
      final request = File(p.join(dir.path, 'request.json'));
      final payload = <String, dynamic>{
        'op': op, 'mode': mode.name, 'form': Map.of(draft.form),
        'json': draft.json, 'mcp': mcp, 'options': Map.of(draft.options),
        'images': op == 'generate' || op == 'autoPlace' ? Map.of(draft.images) : <String, String>{},
        'supportPath': op == 'generate' ? draft.supportPath : null, 'requestPath': request.path,
      };
      // Auto-placement needs filenames only, not base64 image bytes.
      // The web engine preloads and caches decoded assets before its PDF worker.
      if (op == 'generate') {
        progress.value = (step: 'Preparing document...', fraction: .02);
        final port = ReceivePort();
        final subscription = port.listen((message) {
          if (!_disposed && message is String) progress.value = (step: message, fraction: .05);
        });
        try {
          payload['progressPort'] = port.sendPort;
          await compute(_writeRequest, payload);
        } finally {
          await subscription.cancel();
          port.close();
        }
      } else {
        await compute(_writeRequest, payload);
      }
      if (_disposed) throw StateError('PDF Studio closed.');
      final raw = await _channel.invokeMethod<String>('run', request.path);
      if (raw == null) throw StateError('PDF engine returned no result.');
      final data = raw.length > 24000 ? await compute(_decodeResult, raw) : _decodeResult(raw);
      return (data: data, directory: dir);
    } catch (_) {
      if (dir != null && await dir.exists()) await dir.delete(recursive: true);
      rethrow;
    } finally {
      _running = false;
      _generating = false;
      // The Studio owns completion: retain progress through saving and cleanup.
      // Validation, prompt and sample operations never touch generation progress.
    }
  }

  Future<File> verifiedOutput(Directory directory, Object? size) async {
    final file = File(p.join(directory.path, 'output.pdf'));
    if (!await file.exists() || await file.length() != size) {
      throw const FormatException('PDF output is incomplete.');
    }
    final header = await file.openRead(0, 4).first;
    if (String.fromCharCodes(header) != '%PDF') throw const FormatException('Invalid PDF output.');
    return file;
  }

  Future<String?> pasteImage() => _channel.invokeMethod<String>('pasteImage');

  void dispose() {
    _disposed = true;
    _channel.setMethodCallHandler(null);
    unawaited(_channel.invokeMethod<void>('close').catchError((Object _) {}));
    progress.dispose();
  }
}

Future<void> _writeRequest(Map<String, dynamic> payload) async {
  final paths = Map<String, String>.from(payload.remove('images') as Map);
  final progress = payload.remove('progressPort') as SendPort?;
  final autoPlace = payload['op'] == 'autoPlace';
  final options = Map<String, dynamic>.from(payload['options'] as Map)..remove('compress');
  var total = 0;
  Future<String> encodeImage(String path) async {
    final file = File(path);
    final size = await file.length();
    total += size;
    if (size > 12 * 1024 * 1024 || total > 40 * 1024 * 1024) {
      throw const FormatException('Images exceed the 40 MB document limit.');
    }
    final ext = p.extension(path).toLowerCase();
    final type = ext == '.svg' ? 'image/svg+xml' : ext == '.png' ? 'image/png' : 'image/jpeg';
    return 'data:$type;base64,${base64Encode(await file.readAsBytes())}';
  }
  final images = <String, String>{};
  var prepared = 0;
  for (final entry in paths.entries) {
    if (await File(entry.value).exists()) {
      images[entry.key] = autoPlace ? '1' : await encodeImage(entry.value);
    }
    prepared++;
    progress?.send('Reading figure files ($prepared/${paths.length})...');
  }
  options['imageFiles'] = images;
  final support = payload.remove('supportPath') as String?;
  if (support != null && await File(support).exists()) options['supportImageData'] = await encodeImage(support);
  payload['options'] = options;
  final path = payload.remove('requestPath') as String;
  await File(path).writeAsString(jsonEncode(payload), flush: true);
}

Map<String, dynamic> _decodeResult(String raw) => Map<String, dynamic>.from(jsonDecode(raw) as Map);
