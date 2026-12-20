import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'services/firebase_options.dart';
import 'services/network_monitor.dart';
import 'services/release_integrity.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Check the signed release before initializing Firebase or loading account data.
  if (!await checkReleaseIntegrity()) {
    runApp(const IntegrityBlockedApp());
    return;
  }

  // Warm the preferences cache while Firebase restores the account.
  unawaited(SharedPreferences.getInstance().then<void>((_) {}, onError: (Object _) {}));
  unawaited(NetworkMonitor.instance.start());
  var firebaseReady = false;
  if (DefaultFirebaseOptions.isConfigured) {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      firebaseReady = true;
    } catch (_) {
      firebaseReady = false;
    }
  }

  runApp(NotesNavApp(firebaseReady: firebaseReady));
}
