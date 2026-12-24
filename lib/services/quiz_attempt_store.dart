import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/note_models.dart';
import '../features/quiz/models/versioned_quiz.dart';

/// Storage boundary for quiz history. A future SQLite implementation can use
/// the same account-scoped API without changing the quiz UI.
abstract interface class QuizAttemptStore {
  Future<List<QuizAttemptRecord>> read(String scope);
  Future<void> append(String scope, QuizAttemptRecord attempt);
  Future<void> clear(String scope);
}

String _legacyKey(String scope) => 'notesnav_quiz_attempts_v2:$scope';

List<QuizAttemptRecord> _decodeLegacy(String? raw) {
  if (raw == null || raw.isEmpty) return [];
  final rows = jsonDecode(raw);
  if (rows is! List) throw const FormatException('Invalid quiz history');
  return rows.map((row) {
    if (row is! Map<String, dynamic>) throw const FormatException('Invalid quiz attempt');
    return decodeQuizAttempt(row);
  }).toList();
}

/// Compatibility store for unsupported hosts. Never uses the unowned v1 key.
class PreferencesQuizAttemptStore implements QuizAttemptStore {
  @override
  Future<List<QuizAttemptRecord>> read(String scope) async =>
      _decodeLegacy((await SharedPreferences.getInstance()).getString(_legacyKey(scope)));

  @override
  Future<void> append(String scope, QuizAttemptRecord attempt) async {
    final prefs = await SharedPreferences.getInstance();
    final rows = _decodeLegacy(prefs.getString(_legacyKey(scope)))..insert(0, attempt);
    if (!await prefs.setString(_legacyKey(scope), jsonEncode(rows.map((e) => e.toJson()).toList()))) {
      throw StateError('Could not save quiz history.');
    }
  }

  @override
  Future<void> clear(String scope) async {
    if (!await (await SharedPreferences.getInstance()).remove(_legacyKey(scope))) {
      throw StateError('Could not clear quiz history.');
    }
  }
}

/// Versioned, append-only local records in private application storage.
/// Old v2 records are migrated once in chronological order; no 50-attempt cap.
/// A complete temporary file is renamed before any legacy key is removed.
class FileQuizAttemptStore implements QuizAttemptStore {
  FileQuizAttemptStore({Future<Directory> Function()? directoryProvider})
      : _directoryProvider = directoryProvider ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directoryProvider;
  final _fallback = PreferencesQuizAttemptStore();
  static const _header = '{"schema":1}';

  Future<File?> _file(String scope) async {
    if (!RegExp(r'^(guest|uid-[a-f0-9]{64})$').hasMatch(scope)) {
      throw ArgumentError.value(scope, 'scope', 'Invalid account scope');
    }
    Directory root;
    try {
      root = await _directoryProvider();
    } on MissingPluginException {
      return null;
    } on UnsupportedError {
      return null;
    }
    final directory = await Directory(p.join(root.path, 'quiz_attempts_v3')).create(recursive: true);
    return File(p.join(directory.path, '$scope.jsonl'));
  }

  Future<void> _replace(File file, Iterable<QuizAttemptRecord> chronological) async {
    final temp = File('${file.path}.tmp');
    try {
      final buffer = StringBuffer('$_header\n');
      for (final attempt in chronological) {
        buffer.writeln(jsonEncode(attempt.toJson()));
      }
      await temp.writeAsString(buffer.toString(), flush: true);
      await temp.rename(file.path);
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }

  Future<void> _prepare(File file, String scope) async {
    if (await file.exists()) return;
    final prefs = await SharedPreferences.getInstance();
    final old = _decodeLegacy(prefs.getString(_legacyKey(scope)));
    await _replace(file, old.reversed);
    // The file is authoritative now; failure to remove the legacy copy cannot
    // cause duplicate migration. The unscoped v1 history is never touched.
    try { await prefs.remove(_legacyKey(scope)); } catch (_) {}
  }

  Future<List<QuizAttemptRecord>> _read(File file) async {
    final lines = const LineSplitter().convert(await file.readAsString(
      encoding: const Utf8Codec(allowMalformed: true)));
    if (lines.isEmpty || lines.first != _header) {
      throw const FormatException('Unsupported quiz history schema');
    }
    final result = <QuizAttemptRecord>[];
    for (final line in lines.skip(1)) {
      if (line.trim().isEmpty) continue;
      // A killed process can leave a partial final append. Retain all other
      // complete records and never rewrite or discard the source journal.
      try {
        final value = jsonDecode(line);
        if (value is Map<String, dynamic>) result.add(decodeQuizAttempt(value));
      } on FormatException {
        // Incomplete row.
      } on TypeError {
        // Malformed row.
      }
    }
    return result.reversed.toList();
  }

  @override
  Future<List<QuizAttemptRecord>> read(String scope) async {
    final file = await _file(scope);
    if (file == null) return _fallback.read(scope);
    await _prepare(file, scope);
    return _read(file);
  }

  @override
  Future<void> append(String scope, QuizAttemptRecord attempt) async {
    final file = await _file(scope);
    if (file == null) return _fallback.append(scope, attempt);
    await _prepare(file, scope);
    // Validate the schema before modifying an existing journal.
    final prefix = await file.openRead(0, _header.length + 1).transform(utf8.decoder).join();
    if (prefix != '$_header\n') throw const FormatException('Unsupported quiz history schema');
    await file.writeAsString('\n${jsonEncode(attempt.toJson())}\n',
      mode: FileMode.append, flush: true);
  }

  @override
  Future<void> clear(String scope) async {
    final file = await _file(scope);
    if (file == null) return _fallback.clear(scope);
    // An empty journal is a tombstone: migrated preferences cannot reappear.
    await _replace(file, const []);
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.remove(_legacyKey(scope))) {
      throw StateError('Could not clear old quiz history.');
    }
  }
}
