import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'onboarding_screen.dart';

/// Bump only for a materially new onboarding experience, not every CI build.
const onboardingRevision = 4;
const onboardingPreferenceKey = 'notesnav_onboarding_revision';

class OnboardingGate extends StatefulWidget {
  const OnboardingGate({super.key, required this.child, this.tourBuilder});
  final Widget child;
  final Widget Function(VoidCallback finish)? tourBuilder;

  @override
  State<OnboardingGate> createState() => _OnboardingGateState();
}

class _OnboardingGateState extends State<OnboardingGate> {
  bool? _completed;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var completed = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      completed = (prefs.getInt(onboardingPreferenceKey) ?? 0) >= onboardingRevision;
    } catch (_) {
      // A preference failure must not prevent access to the app.
    }
    if (mounted) setState(() => _completed = completed);
  }

  void _finish() {
    if (_completed == true) return;
    setState(() => _completed = true);
    _persist();
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(onboardingPreferenceKey, onboardingRevision);
    } catch (_) {
      // Continue this session even if local storage is unavailable.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_completed == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_completed!) return widget.child;
    return widget.tourBuilder?.call(_finish) ?? OnboardingScreen(onFinished: _finish);
  }
}
