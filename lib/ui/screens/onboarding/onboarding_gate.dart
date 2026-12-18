import 'package:flutter/material.dart';
import '../../widgets/app_progress.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../services/update_service.dart' show appBuild;
import 'onboarding_screen.dart';

/// Track both the welcome content revision and the installed release build.
const onboardingRevision = 5;
const onboardingPreferenceKey = 'notesnav_onboarding_revision';
const onboardingBuildPreferenceKey = 'notesnav_onboarding_build';

class OnboardingGate extends StatefulWidget {
  const OnboardingGate({super.key, required this.child, this.tourBuilder,
    this.buildNumber = appBuild});
  final Widget child;
  final int buildNumber;
  final Widget Function(VoidCallback finish)? tourBuilder;

  @override
  State<OnboardingGate> createState() => _OnboardingGateState();
}

class _OnboardingGateState extends State<OnboardingGate> {
  bool? _completed;
  bool _returningUser = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var completed = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final revision = prefs.getInt(onboardingPreferenceKey) ?? 0;
      final completedBuild = prefs.getInt(onboardingBuildPreferenceKey);
      _returningUser = revision > 0 || completedBuild != null;
      completed = revision >= onboardingRevision &&
          completedBuild == widget.buildNumber;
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
      await prefs.setInt(onboardingBuildPreferenceKey, widget.buildNumber);
    } catch (_) {
      // Continue this session even if local storage is unavailable.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_completed == null) {
      return const Scaffold(body: Center(child: AppLoadingIndicator()));
    }
    if (_completed!) return widget.child;
    return widget.tourBuilder?.call(_finish) ?? OnboardingScreen(
      onFinished: _finish, allowSkip: _returningUser,
    );
  }
}
