import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ui/widgets/settings_detail_row.dart';

enum ReminderTarget { focus, quick, global, beu, resources }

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

  static const reminderDescription =
    'Study prompts for Focus Mode, notes, PYQs and books. Up to twice daily.';

  static Widget settingsRow() => const _ReminderSettingsRow();
}

class _ReminderSettingsRow extends StatefulWidget {
  const _ReminderSettingsRow();

  @override
  State<_ReminderSettingsRow> createState() => _ReminderSettingsRowState();
}

class _ReminderSettingsRowState extends State<_ReminderSettingsRow> with WidgetsBindingObserver {
  bool? enabled;
  bool allowed = false;
  bool failed = false;
  bool busy = false;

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
    if (!mounted || busy) return;
    setState(() { busy = true; });
    try {
      if (action != null) await StudyReminders.channel.invokeMethod<dynamic>(action, on);
      final data = await StudyReminders.channel.invokeMapMethod<String, bool>('status');
      if (!mounted) return;
      if (data == null || !data.containsKey('enabled') || !data.containsKey('allowed')) {
        throw const FormatException('Missing reminder settings');
      }
      setState(() {
        enabled = data['enabled'] == true;
        allowed = data['allowed'] == true;
        failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() { busy = false; });
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SettingsDetailRow(
        title: 'Study reminders',
        subtitle: StudyReminders.reminderDescription,
        trailing: enabled == null
          ? (busy ? const SizedBox(width: 24, height: 24,
              child: CircularProgressIndicator(strokeWidth: 2))
            : const Text('Unavailable'))
          : Switch(
              value: enabled!,
              onChanged: busy || failed ? null : (v) => _refresh('set', v),
            ),
      ),
      if (failed)
        TextButton(onPressed: busy ? null : () => _refresh(), child: const Text('Retry notification settings'))
      else if (enabled == true && !allowed)
        TextButton(onPressed: busy ? null : () => _refresh('permission'),
          child: const Text('Allow notifications in Android settings')),
    ],
  );
}
