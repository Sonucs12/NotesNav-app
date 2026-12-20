import 'dart:async';

import 'package:flutter/material.dart';

import '../../ui/widgets/messages.dart';
import '../../ui/widgets/app_bottom_sheet.dart';
import '../../ui/widgets/settings_detail_row.dart';
import '../../ui/widgets/ui_spacing.dart';
import '../../ui/widgets/section_card.dart';
import 'focus_controls.dart';
import 'focus_insights.dart';
import 'focus_session.dart';
import 'focus_tree.dart';
import 'grove_screen.dart';
import 'grove_state.dart';

class StudyFocusScreen extends StatefulWidget {
  const StudyFocusScreen({super.key});
  static bool visible = false;

  @override
  State<StudyFocusScreen> createState() => _StudyFocusScreenState();
}

class _StudyFocusScreenState extends State<StudyFocusScreen> with WidgetsBindingObserver {
  FocusSession? session;
  final selected = <String>{};
  final minutes = ValueNotifier(25);
  final grove = ValueNotifier(GroveState(const {}));
  Timer? boundary;
  bool busy = false, failed = false, foreground = true;

  @override
  void initState() {
    super.initState();
    StudyFocusScreen.visible = true;
    WidgetsBinding.instance.addObserver(this);
    _run('status');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    StudyFocusScreen.visible = false;
    boundary?.cancel();
    grove.dispose();
    minutes.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    boundary?.cancel();
    if (foreground) _run('status');
  }

  Future<void> _run(String action, {int? schedule, bool? on}) async {
    if (busy || !mounted) return;
    if ((action == 'start' || action == 'schedule') && selected.isEmpty) {
      showMessage(context, 'Choose at least one app.');
      return;
    }
    if (action == 'start' && session?.commitment == true) {
      final names = selected.map((id) => session!.apps[id] ?? id).join(', ');
      if (!await _confirm('Commit to ${minutes.value} minutes?',
          'I’ll stay away from $names until the timer finishes. '
          'Breaks are off. An emergency exit requires my screen lock and ends this tree.',
          'Confirm and start') || !mounted) return;
    }
    busy = true;
    try {
      final value = await FocusSession.request(action,
        apps: selected, minutes: minutes.value, schedule: schedule, on: on);
      if (!mounted) return;
      if (session != null && value.grove.completed > session!.grove.completed) {
        showMessage(context, value.trees == 1 ? 'Your first tree has grown!'
          : 'Session complete! Your grove has ${value.trees} trees.');
      }
      final previous = session;
      grove.value = value.grove;
      if ((action == 'water' || action == 'feed') && previous != null &&
          previous.end == value.end && previous.pause == value.pause &&
          previous.enabled == value.enabled && previous.trees == value.trees) {
        session = value;
        return;
      }
      if (session == null || value.active) {
        selected..clear()..addAll(value.selected);
        minutes.value = value.minutes;
      }
      setState(() {
        session = value;
        failed = false;
      });
      boundary?.cancel();
      final at = value.active ? (value.resting ? value.pause : value.end) : value.next;
      if (foreground) {
        final now = DateTime.now();
        final midnight = DateTime(now.year, now.month, now.day + 1).millisecondsSinceEpoch;
        final next = at > 0 && at < midnight ? at : midnight;
        final delay = next - now.millisecondsSinceEpoch;
        boundary = Timer(Duration(milliseconds: delay + 100), () => _run('status'));
      }
    } catch (_) {
      if (!mounted) return;
      if (session == null) {
        setState(() => failed = true);
      } else {
        showMessage(context, 'Check Focus Mode access and try again.', error: true);
      }
    } finally {
      busy = false;
    }
  }

  Future<bool> _confirm(String title, String body, String action) async =>
      await showDialog<bool>(context: context, builder: (context) => AlertDialog(
        title: Text(title), content: SingleChildScrollView(child: Text(body)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
        ],
      )) ?? false;

  Future<void> _settings() async {
    final current = session!;
    final notifications = ValueNotifier(current.notifications);
    final commitment = ValueNotifier(current.commitment);
    String? choice;
    try {
      choice = await showAppBottomSheet<String>(context: context, builder: (sheet) {
        Widget setting(String title, String subtitle, ValueNotifier<bool> listenable,
            String action, {bool enabled = true}) {
          Future<void> update(bool on) async {
            await _run(action, on: on);
            if (!sheet.mounted || !mounted) return;
            listenable.value = action == 'notifications'
                ? session!.notifications : session!.commitment;
          }
          return MergeSemantics(child: InkWell(
            onTap: enabled ? () => update(!listenable.value) : null,
            borderRadius: BorderRadius.circular(UiSpacing.rowRadius),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: UiSpacing.sheetMenuInset),
              child: SettingsDetailRow(title: title, subtitle: subtitle,
                trailing: SettingsSwitch(valueListenable: listenable,
                  onChanged: enabled ? update : null))),
          ));
        }
        return AppSheetMenu(title: 'Focus settings', children: [
          setting('Countdown notification',
            'Show remaining time and breaks in Android notifications.',
            notifications, 'notifications'),
          const SizedBox(height: UiSpacing.cardGap),
          setting('Commitment mode', !current.secure && !current.commitment
            ? 'Set a screen lock on your phone to use this option.'
            : 'Confirm with your device lock to start or leave early. Manual sessions only, with no breaks.',
            commitment, 'commitment',
            enabled: !current.active && (current.secure || current.commitment)),
          if (current.locked)
            AppSheetActionRow(icon: Icons.lock_open_outlined, title: 'Emergency exit',
              onTap: () => Navigator.pop(sheet, 'exit')),
        ]);
      });
    } finally {
      notifications.dispose();
      commitment.dispose();
    }
    if (choice == 'exit' && mounted && session?.locked == true &&
        await _confirm('Leave early?', 'This tree will not be saved. Your planted trees will lose some leaves, but you can restore them.',
          'Continue') && mounted) {
      await _run('exit');
    }
  }

  Future<void> _access() async {
    final agree = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('Allow Focus Mode access?'),
      content: const SingleChildScrollView(child: Text(
        'NotesNav uses Android Accessibility to detect when supported apps open. '
        'During a session, opening an app you selected sends you back to Home. '
        'It may appear briefly.\n\n'
        'NotesNav checks the app name only. It does not read messages or screen content. '
        'Your choices, timer and daily count stay on this device.\n\n'
        'Enable NotesNav Focus Mode in Accessibility settings. You can turn it off there anytime.')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Agree and continue')),
      ],
    ));
    if (agree == true && mounted) await _run('settings');
  }

  Future<void> _schedule(FocusSession value) async {
    final time = await showTimePicker(context: context,
      initialTime: value.schedule < 0 ? TimeOfDay.now() : _time(value.schedule));
    if (time != null && mounted) {
      await _run('schedule', schedule: time.hour * 60 + time.minute);
    }
  }

  TimeOfDay _time(int minute) => TimeOfDay(hour: minute ~/ 60, minute: minute % 60);

  @override
  Widget build(BuildContext context) {
    final value = session;
    return Scaffold(
      appBar: AppBar(title: const Text('Focus Mode'), actions: [
        IconButton(tooltip: 'Focus settings', onPressed: value == null ? null : _settings,
          icon: const Icon(Icons.settings_outlined)),
      ]),
      body: SafeArea(top: false, child: value == null
        ? Center(child: failed
            ? TextButton(onPressed: () => _run('status'), child: const Text('Retry Focus Mode'))
            : const CircularProgressIndicator())
        : _FocusBody(children: [
          if (!value.enabled)
            SectionCard(icon: Icons.accessibility_new, title: 'Access required', children: [
              const Text('App blocking is off. Enable access to use Focus Mode.'),
              FilledButton(onPressed: _access, child: const Text('Review access')),
            ]),
          if (value.active)
            SectionCard(icon: Icons.timer_outlined,
              title: value.resting ? 'On break' : 'Study timer', children: [
                _Countdown(key: ValueKey(value.resting ? value.pause : value.end),
                  deadline: value.resting ? value.pause : value.end,
                  resting: value.resting, duration: value.resting ? 300000 : value.sessionMs),
                Text(value.selected.map((id) => value.apps[id] ?? id).join(' · ')),
                if (value.resting)
                  const Text('The study timer continues. Restrictions resume on the next app opening.'),
                if (value.locked)
                  const Text('Commitment active · Emergency exit in Focus settings')
                else Wrap(spacing: 8, children: [
                  FilledButton.tonal(onPressed: () => _run(value.resting ? 'resume' : 'break'),
                    child: Text(value.resting ? 'Resume now' : '5 min break')),
                  TextButton(onPressed: () => _run('end'), child: const Text('End session')),
                ]),
              ])
          else ...[
            FocusApps(apps: value.apps, selected: selected),
            SectionCard(icon: Icons.timer_outlined, title: 'Study duration', children: [
              DurationDial(minutes: minutes),
              if (value.schedule >= 0)
                const Text('Your app choices also apply to the daily schedule when you start.'),
              FilledButton.icon(onPressed: value.enabled ? () => _run('start') : null,
                icon: const Icon(Icons.play_arrow_rounded), label: Text(value.commitment ? 'Start commitment' : 'Start focus')),
              TextButton(onPressed: value.enabled ? () => _schedule(value) : null,
                child: Text(value.schedule < 0 ? 'Set daily schedule' : 'Update daily schedule')),
            ]),
          ],
          if (value.schedule >= 0)
            SectionCard(icon: Icons.schedule, title: 'Daily schedule', children: [
              Text('Every day at ${_time(value.schedule).format(context)} · ${value.dailyMinutes} min'),
              Text(value.selected.map((id) => value.apps[id] ?? id).join(' · ')),
              if (!value.active)
                TextButton(onPressed: () => _run('cancelSchedule'), child: const Text('Remove schedule')),
            ]),
          ValueListenableBuilder<GroveState>(valueListenable: grove, builder: (_, state, __) {
            void open() => Navigator.of(context).push<void>(MaterialPageRoute(
              builder: (_) => GroveScreen(state: grove, onCare: (action) => _run(action))));
            return SectionCard(icon: Icons.forest_outlined, title: 'My grove · ${state.trees}',
              onHeaderTap: open, trailing: const Icon(Icons.chevron_right), children: [
                InkWell(onTap: open, child: FocusTree(
                  key: ValueKey((state.trees, state.health)), count: state.trees,
                  progress: 1, health: state.health, height: 114)),
                Text(state.trees == 0 ? state.advice : '${state.status} · ${state.health}% health'),
                TextButton(onPressed: open, child: const Text('View and care for grove')),
              ]);
          }),
          FocusInsights(key: const ValueKey('insights'), session: value,
            onGrove: (state) { if (mounted) grove.value = state; }),
          if (value.enabled && !value.locked)
            TextButton(onPressed: () => _run('settings'), child: const Text('Manage accessibility access')),
        ])),
    );
  }
}

class _FocusBody extends StatelessWidget {
  const _FocusBody({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 664),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12,
        children: [
          for (final child in children)
            if (child is FocusApps) child
            else Padding(key: child.key, padding: const EdgeInsets.symmetric(horizontal: 12),
              child: child),
        ]),
    )),
  );
}

class _Countdown extends StatefulWidget {
  const _Countdown({super.key, required this.deadline, required this.duration, required this.resting});
  final bool resting;
  final int deadline, duration;

  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown> with WidgetsBindingObserver {
  Timer? ticker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  void _start() {
    ticker?.cancel();
    ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (DateTime.now().millisecondsSinceEpoch >= widget.deadline) timer.cancel();
      setState(() {});
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    ticker?.cancel();
    if (state == AppLifecycleState.resumed) _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ms = widget.deadline - DateTime.now().millisecondsSinceEpoch;
    final seconds = ms <= 0 ? 0 : (ms / 1000).ceil();
    final colors = Theme.of(context).colorScheme;
    return RepaintBoundary(child: Center(child: SizedBox.square(
      dimension: 218,
      child: Stack(alignment: Alignment.center, children: [
        Positioned.fill(child: CircularProgressIndicator(
          value: (1 - ms / widget.duration).clamp(0.0, 1.0).toDouble(),
          backgroundColor: colors.surfaceContainerHighest,
          strokeWidth: 11, strokeCap: StrokeCap.round,
          semanticsLabel: 'Elapsed time',
        )),
        Column(mainAxisSize: MainAxisSize.min, children: [
          if (widget.resting) Icon(Icons.coffee_rounded, size: 52, color: colors.primary)
          else SizedBox(width: 160, child: FocusTree(
            progress: ((1 - ms / widget.duration).clamp(0.0, 1.0) * 20).floor() / 20, height: 78)),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 30), child: FittedBox(child: Text(
          '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
          style: Theme.of(context).textTheme.displayMedium?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()])))),
        ]),
      ]),
    )));
  }
}
