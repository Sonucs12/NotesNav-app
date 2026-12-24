import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/workspace_models.dart';

/// Stores user-owned choices only. Catalog and web metadata remain in their
/// existing shared caches; no PDF bytes or premium delivery URLs are copied.
class WorkspaceStore {
  WorkspaceStore(String uid) : _prefix = 'workspace:v1:${sha256.convert(utf8.encode(uid))}:';
  final String _prefix;
  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();
  String _unitsKey(WorkspaceProfile p, String subject) =>
    '$_prefix units:${sha256.convert(utf8.encode(jsonEncode([p.identity, subject])))}';
  Future<WorkspaceProfile?> loadProfile() async {
    try {
      final raw = (await _prefs).getString('${_prefix}profile');
      return raw == null ? null : WorkspaceProfile.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) { return null; }
  }
  Future<void> saveProfile(WorkspaceProfile p) async {
    if (!await (await _prefs).setString('${_prefix}profile', jsonEncode(p.toJson()))) {
      throw StateError('Could not save workspace');
    }
  }
  Future<List<SyllabusUnit>> loadUnits(WorkspaceProfile p, String id) async {
    try {
      final raw = (await _prefs).getString(_unitsKey(p, id));
      return raw == null ? const [] : List.unmodifiable((jsonDecode(raw) as List)
        .map((j) => SyllabusUnit.fromJson(Map<String, dynamic>.from(j as Map))));
    } catch (_) { return const []; }
  }
  Future<void> saveUnits(WorkspaceProfile p, String id, List<SyllabusUnit> units) async {
    if (!await (await _prefs).setString(_unitsKey(p,id),
      jsonEncode(units.map((u) => u.toJson()).toList()))) {
      throw StateError('Could not save syllabus progress');
    }
  }
}
