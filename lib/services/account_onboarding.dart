import 'package:shared_preferences/shared_preferences.dart';

/// Local, UID-scoped continuation of a new-account tour across email
/// verification, process restarts and the regular login route.
class AccountOnboarding {
  static String _key(String uid) => 'notesnav_pending_account_tour:$uid';

  static Future<void> markPending(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key(uid), true);
    } catch (_) {
      // AuthResult still drives the tour in the current session.
    }
  }

  static Future<bool> isPending(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_key(uid)) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> complete(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key(uid));
    } catch (_) {
      // Do not block an authenticated session on local storage.
    }
  }
}
