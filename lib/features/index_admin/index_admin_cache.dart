import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// UI cache only. The report endpoint still checks admin permission on every request.
class IndexAdminCache {
  static const accessTtl = Duration(days: 30);
  static const deniedTtl = Duration(minutes: 30);
  static const reportTtl = Duration(minutes: 30);
  static const _maxReportLength = 2 * 1024 * 1024;
  static String _accessKey(String uid) => 'index_admin_access_v1_$uid';
  static String _reportKey(String uid) => 'index_admin_report_v1_$uid';

  static bool _fresh(Object? raw, Duration ttl, DateTime now) {
    if (raw is! int) return false;
    final age = now.millisecondsSinceEpoch - raw;
    return age >= 0 && age < ttl.inMilliseconds;
  }

  static Future<bool?> access(String uid, {DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final raw = jsonDecode(prefs.getString(_accessKey(uid)) ?? 'null');
      if (raw is! Map || raw['allowed'] is! bool) return null;
      final allowed = raw['allowed'] as bool;
      return _fresh(raw['at'], allowed ? accessTtl : deniedTtl, now ?? DateTime.now())
          ? allowed : null;
    } catch (_) { return null; }
  }

  static Future<void> rememberAccess(String uid, bool allowed, {DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_accessKey(uid), jsonEncode({
      'allowed': allowed, 'at': (now ?? DateTime.now()).millisecondsSinceEpoch,
    }));
    if (!allowed) await prefs.remove(_reportKey(uid));
  }

  static Future<({Map<String, dynamic> report, bool fresh})?> report(String uid, {DateTime? now}) async {
    final time = now ?? DateTime.now();
    if (await access(uid, now: time) != true) return null;
    final prefs = await SharedPreferences.getInstance();
    try {
      final text = prefs.getString(_reportKey(uid));
      if (text == null || text.length > _maxReportLength) return null;
      final raw = jsonDecode(text);
      if (raw is! Map || raw['report'] is! Map || raw['report']['version'] != 1 ||
          !_fresh(raw['at'], accessTtl, time)) return null;
      return (report: Map<String, dynamic>.from(raw['report'] as Map),
        fresh: _fresh(raw['at'], reportTtl, time));
    } catch (_) { return null; }
  }

  static Future<void> rememberReport(String uid, Map<String, dynamic> report, {DateTime? now}) async {
    if (report['version'] != 1) return;
    final prefs = await SharedPreferences.getInstance();
    final text = jsonEncode({'at': (now ?? DateTime.now()).millisecondsSinceEpoch, 'report': report});
    if (text.length <= _maxReportLength) await prefs.setString(_reportKey(uid), text);
  }

  static Future<void> clear(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_accessKey(uid));
    await prefs.remove(_reportKey(uid));
  }
}
