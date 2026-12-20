import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum ReminderTarget { focus, quick, global, beu }

class StudyReminders {
  static const channel = MethodChannel('notesnav/study_reminders');
  final ValueChanged<ReminderTarget> onOpen;
  StudyReminders(this.onOpen);
  bool _attached = false;

  Future<void> attach() async {
    if (_attached) return;
    _attached = true;
    channel.setMethodCallHandler((call) async {
      if (call.method == 'available') await _consume('consume');
    });
    await _consume('start');
  }

  Future<void> _consume(String method) async {
    try {
      final route = await channel.invokeMethod<String>(method);
      if (!_attached) return;
      for (final target in ReminderTarget.values) {
        if (route == target.name) onOpen(target);
      }
    } on PlatformException {
      // Reminder scheduling must never block the home screen.
    } on MissingPluginException {
      // No Android host in widget tests.
    }
  }

  void dispose() {
    if (_attached) channel.setMethodCallHandler(null);
    _attached = false;
  }

  static Future<void> showSettings(BuildContext context) =>
    showModalBottomSheet<void>(context: context, showDragHandle: true,
      useSafeArea: true, builder: (_) => const _ReminderSettings());
}

class _ReminderSettings extends StatefulWidget {
  const _ReminderSettings();

  @override
  State<_ReminderSettings> createState() => _ReminderSettingsState();
}

class _ReminderSettingsState extends State<_ReminderSettings> with WidgetsBindingObserver {
  bool? enabled;
  bool allowed = false;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _refresh([String? action, bool? on]) async {
    try {
      if (action != null) await StudyReminders.channel.invokeMethod<dynamic>(action, on);
      final data = await StudyReminders.channel.invokeMapMethod<String, bool>('status');
      if (!mounted) return;
      setState(() {
        enabled = data?['enabled'] == true;
        allowed = data?['allowed'] == true;
        failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(child: SingleChildScrollView(
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text('Study reminders', style: Theme.of(context).textTheme.titleLarge),
      SwitchListTile(title: const Text('Send study reminders'),
        subtitle: const Text('Focus Mode, semester notes, PYQs and books. Up to twice a day '
          'between 8 AM and 9 PM, at varying times. Silent during focus sessions.'),
        value: enabled == true, onChanged: enabled == null ? null : (v) => _refresh('set', v)),
      if (failed)
        TextButton(onPressed: () => _refresh(), child: const Text('Retry notification settings'))
      else if (enabled == true && !allowed)
        TextButton(onPressed: () => _refresh('permission'),
          child: const Text('Allow notifications in Android settings')),
      const SizedBox(height: 12),
    ]),
  ));
}
