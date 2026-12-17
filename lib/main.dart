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

  await NetworkMonitor.instance.start();
  runApp(NotesNavApp(firebaseReady: firebaseReady));
}
