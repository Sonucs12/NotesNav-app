import 'package:flutter/material.dart';

import 'controllers/settings_controller.dart';
import 'services/firebase_options.dart';
import 'services/verification_links.dart';
import 'ui/screens/home_screen.dart';
import 'ui/screens/email_verification_screen.dart';
import 'ui/screens/onboarding/onboarding_gate.dart';
import 'ui/theme.dart';
import 'ui/widgets/page_body.dart';
import 'ui/widgets/messages.dart';
import 'ui/widgets/section_card.dart';
import 'ui/widgets/smooth_scroll.dart';

class NotesNavApp extends StatefulWidget {
  const NotesNavApp({super.key, required this.firebaseReady});

  final bool firebaseReady;

  @override
  State<NotesNavApp> createState() => _NotesNavAppState();
}

class _NotesNavAppState extends State<NotesNavApp> {
  final _settings = SettingsController();
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  VerificationLinks? _verificationLinks;

  @override
  void initState() {
    super.initState();
    _settings.load();
    if (widget.firebaseReady) {
      _verificationLinks = VerificationLinks.instance;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _verificationLinks?.start((message, error) {
          final messenger = _messenger.currentState;
          if (messenger == null) return;
          showMessengerMessage(messenger, message, error: error,
            variant: MessageDuration.important);
        });
      });
    }
  }

  @override
  void dispose() {
    _verificationLinks?.stop();
    _settings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _settings,
      child: widget.firebaseReady
          ? PendingVerificationGate(child: OnboardingGate(child: HomeScreen(settings: _settings)))
          : _SetupRequiredScreen(),
      builder: (context, child) => MaterialApp(
        title: 'NotesNav',
        scaffoldMessengerKey: _messenger,
        debugShowCheckedModeBanner: false,
        scrollBehavior: const AppScrollBehavior(),
        theme: appTheme(Brightness.light),
        darkTheme: appTheme(Brightness.dark),
        themeMode: switch (_settings.value.theme) {
          'light' => ThemeMode.light,
          'dark' => ThemeMode.dark,
          _ => ThemeMode.system,
        },
        home: child,
      ),
    );
  }
}

class _SetupRequiredScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('NotesNav Setup')),
      body: PageBody(
        title: 'Firebase Setup Required',
        children: [
          SectionCard(
            icon: Icons.settings_suggest_outlined,
            title: 'Run FlutterFire Configure',
            children: [
              Text(
                DefaultFirebaseOptions.isConfigured
                    ? 'Firebase initialization failed. Check your keys.'
                    : 'Run `flutterfire configure` inside `notesnav_app/` (or pass `--dart-define` Firebase keys) to connect to your NotesNav Firestore & Auth.',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
