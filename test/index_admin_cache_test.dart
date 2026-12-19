import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:notesnav_app/features/index_admin/index_admin_cache.dart';

void main() {
  final now = DateTime.utc(2026, 1, 1);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('admin access is scoped to UID and expires after 30 days', () async {
    await IndexAdminCache.rememberAccess('admin', true, now: now);
    expect(await IndexAdminCache.access('admin', now: now.add(const Duration(days: 29))), true);
    expect(await IndexAdminCache.access('admin', now: now.add(const Duration(days: 30))), isNull);
    expect(await IndexAdminCache.access('other', now: now), isNull);
  });

  test('report remains readable when stale but denied access clears it', () async {
    await IndexAdminCache.rememberAccess('admin', true, now: now);
    await IndexAdminCache.rememberReport('admin', {'version': 1, 'latest': {'total': 42}}, now: now);
    expect((await IndexAdminCache.report('admin', now: now))?.fresh, true);
    expect((await IndexAdminCache.report('admin', now: now.add(const Duration(minutes: 30))))?.fresh, false);
    expect(await IndexAdminCache.report('other', now: now), isNull);
    await IndexAdminCache.rememberAccess('admin', false, now: now);
    expect(await IndexAdminCache.report('admin', now: now), isNull);
    expect(await IndexAdminCache.access('admin', now: now), false);
    expect(await IndexAdminCache.access('admin', now: now.add(const Duration(minutes: 30))), isNull);
    await IndexAdminCache.rememberAccess('admin', true, now: now);
    expect(await IndexAdminCache.report('admin', now: now), isNull);
  });

  test('sign out clears admin and report cache', () async {
    await IndexAdminCache.rememberAccess('admin', true, now: now);
    await IndexAdminCache.rememberReport('admin', {'version': 1}, now: now);
    await IndexAdminCache.clear('admin');
    expect(await IndexAdminCache.access('admin', now: now), isNull);
    expect(await IndexAdminCache.report('admin', now: now), isNull);
  });
}
