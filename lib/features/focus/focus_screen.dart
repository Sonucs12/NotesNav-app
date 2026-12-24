import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show ValueListenable;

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
import 'grove_details.dart';
import 'grove_growth_clock.dart';
import 'grove_scene.dart';
import 'grove_state.dart';

const _strictDescription = 'No breaks. Emergency release requires your phone screen lock.';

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
  final growthClock = GroveGrowthClock();
  Timer? boundary;
  bool busy = false, failed = false, foreground = true;
  int showingCompletion = 0;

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
    growthClock.dispose();
    minutes.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    boundary?.cancel();
    if (foreground) _run('status');
    else growthClock.suspend();
  }

  Future<void> _run(String action, {int? schedule, bool? on, String? appId,
      int? breakMinutes, int? expectedEnd}) async {
    if (busy || !mounted) return;
    if ((action == 'start' || action == 'schedule') && selected.isEmpty) {
      showMessage(context, 'Choose at least one app.');
      return;
    }
    if (action == 'start' && session?.commitment == true) {
      final names = selected.map((id) => session!.apps[id] ?? id).join(', ');
      if (!await _confirm('Ready to commit?',
          'For the next ${focusDuration(minutes.value)}, I’ll stay off $names and grow my tree.\n\n'
          'No breaks or stop button. Leaving early costs your tree some leaves.',
          'I’m ready') || !mounted) return;
    }
    busy = true;
    try {
      final value = await FocusSession.request(action,
        apps: selected, minutes: minutes.value, schedule: schedule, on: on,
        appId: appId, breakMinutes: breakMinutes, expectedEnd: expectedEnd);
      if (!mounted) return;
      final previous = session;
      grove.value = value.grove;
      growthClock.update(value, foreground: foreground);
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
      if (value.completionId > 0 && value.completionId != showingCompletion) {
        showingCompletion = value.completionId;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_showCompletion(value));
        });
      }
      boundary?.cancel();
      final at = value.nextBoundary(DateTime.now().millisecondsSinceEpoch);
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

  Future<bool> _confirm(String title, String body, String action, {String dismiss = 'Cancel'}) async =>
      await showDialog<bool>(context: context, builder: (context) => AlertDialog(
        title: Text(title), content: SingleChildScrollView(child: Text(body)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(dismiss)),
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
            child: Padding(padding: const EdgeInsets.all(UiSpacing.sheetMenuInset),
              child: SettingsDetailRow(title: title, subtitle: subtitle,
                trailing: SettingsSwitch(valueListenable: listenable,
                  onChanged: enabled ? update : null))),
          ));
        }
        return AppSheetMenu(title: 'Focus settings', children: [
          setting('Countdown notification',
            'Show time left and breaks.',
            notifications, 'notifications'),
          setting('Strict focus mode', !current.secure && !current.commitment
            ? 'Set a screen lock first.'
            : 'No breaks or early stop.',
            commitment, 'commitment',
            enabled: !current.active && (current.secure || current.commitment)),
          if (current.locked)
            _centerExit(sheet, () => Navigator.pop(sheet, 'exit')),
        ]);
      });
    } finally {
      notifications.dispose();
      commitment.dispose();
    }
    if (choice != 'exit' || !mounted || session?.locked != true) return;
    await _leaveStrict();
  }

  Future<void> _leaveStrict() async {
    final active = session!;
    final left = active.end - DateTime.now().millisecondsSinceEpoch;
    if (left <= 0) return;
    final done = (active.sessionMs - left) ~/ 60000;
    final progress = done > 0 ? 'You’ve focused for ${focusDuration(done)}. ' : '';
    final remaining = left < 60000 ? 'Less than a minute' : focusDuration((left + 59999) ~/ 60000);
    if (await _confirm('Keep growing your tree?',
        '$progress$remaining left in this timer. Leaving early costs your growing tree some health, but earned growth stays.',
        'Leave early', dismiss: 'Keep focusing') && mounted &&
        session?.end == active.end && session?.locked == true) {
      await _run('exit');
    }
  }

  Future<void> _showCompletion(FocusSession done) async {
    final openGrove = await showDialog<bool>(context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Focus complete!'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TweenAnimationBuilder<double>(
            duration: const Duration(milliseconds: 1200),
            curve: Curves.easeOutBack,
            tween: Tween<double>(begin: .1, end: 1),
            builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
            child: FocusTree(progress: GrovePresentation(done.grove).fraction,
              health: done.grove.health, height: 138,
              seed: done.grove.trees + 17),
          ),
          const SizedBox(height: 12),
          GroveGrowthSummary(presentation: GrovePresentation(done.grove)),
          const SizedBox(height: 8),
          Text('${done.grove.trees} mature trees · Progress saved', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FocusedApps(apps: done.apps, selected: done.completionApps),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Done')),
          FilledButton(onPressed: () => Navigator.pop(dialog, true),
            child: const Text('View your grove')),
        ],
      ));
    if (!mounted) return;
    await _run('ackCompletion');
    if (openGrove == true && mounted) {
      Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => GroveScreen(state: grove, growth: growthClock,
          onCare: (action) => _run(action))));
    }
  }

  Widget _centerExit(BuildContext context, VoidCallback onTap) => Center(
    child: Padding(padding: const EdgeInsets.only(top: 8),
      child: TextButton.icon(
        style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
        onPressed: onTap, icon: const Icon(Icons.lock_open_outlined),
        label: const Text('Emergency exit'))));

  Future<void> _appActions(String id) async {
    final current = session;
    if (current == null || !current.active || !current.activeApps.contains(id)) return;
    final name = current.apps[id] ?? id;
    final action = await showAppBottomSheet<String>(context: context,
      builder: (sheet) => StreamBuilder<int>(
        stream: Stream.periodic(const Duration(seconds: 1), (_) =>
          DateTime.now().millisecondsSinceEpoch),
        builder: (context, snapshot) {
          final now = snapshot.data ?? DateTime.now().millisecondsSinceEpoch;
          final rest = current.appBreaks[id];
          return AppSheetMenu(title: name, children: [
            if (rest?.activeAt(now) == true)
              AppSheetActionRow(icon: Icons.play_arrow_rounded, title: 'Resume now',
                onTap: () => Navigator.pop(sheet, 'resume')),
            for (final duration in current.availableBreakMinutes(id, now))
              AppSheetActionRow(icon: Icons.coffee_outlined,
                title: 'Take a $duration min break',
                onTap: () => Navigator.pop(sheet, '$duration')),
            if (current.availableBreakMinutes(id, now).isNotEmpty)
              const Padding(padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Text('Growth pauses during breaks, and leaves dry slightly.', textAlign: TextAlign.center)),
            if (now < current.end)
              _centerExit(sheet, () => Navigator.pop(sheet, 'exit')),
          ]);
        },
      ));
    if (!mounted || session?.end != current.end ||
        session?.activeApps.contains(id) != true) return;
    final duration = int.tryParse(action ?? '');
    if (duration != null) {
      if (!session!.availableBreakMinutes(id, DateTime.now().millisecondsSinceEpoch)
          .contains(duration)) return;
      await _run('appBreak', appId: id, breakMinutes: duration, expectedEnd: current.end);
    } else if (action == 'resume') {
      if (session!.appBreaks[id]?.activeAt(DateTime.now().millisecondsSinceEpoch) != true) return;
      await _run('appResume', appId: id, expectedEnd: current.end);
    } else if (action == 'exit') {
      final last = current.activeApps.length == 1;
      if (!await _confirm('Release $name?',
        last ? 'This is the last focused app. The timer will end and your tree will lose some health. Earned growth stays.'
          : 'Only $name will be released for the rest of this session. Your growing tree will lose some health.',
        'Leave early', dismiss: 'Keep focusing') || !mounted ||
        session?.end != current.end || session?.activeApps.contains(id) != true) return;
      await _run('appExit', appId: id, expectedEnd: current.end);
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
      initialTime: value.schedule < 0 ? TimeOfDay.now() : _time(value.schedule),
      initialEntryMode: TimePickerEntryMode.dialOnly,
      helpText: 'Drag the clock hand to set a daily time',
      builder: (context, child) => Theme(data: Theme.of(context).copyWith(
        timePickerTheme: TimePickerThemeData(
          dialBackgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
          dialHandColor: Theme.of(context).colorScheme.primary,
        )), child: child!));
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
            SectionCard(icon: Icons.timer_outlined, fullWidthRows: true,
              title: 'Study timer', children: [
                _Countdown(key: ValueKey(value.end), deadline: value.end,
                  resting: false, duration: value.sessionMs, grove: grove, growth: growthClock),
                SectionCardRows(children: [
                  FocusedApps(apps: value.apps, selected: value.activeApps,
                    breaks: value.appBreaks, onTap: _appActions),
                ]),
                if (value.locked)
                  Text(value.secure
                    ? 'Strict focus is on. Finish the timer to grow your tree.'
                    : 'Restore your phone screen lock to leave early, or let the timer finish.',
                    textAlign: TextAlign.start)
                else Center(child: TextButton(onPressed: () => _run('end'),
                  child: const Text('End session'))),
                const SizedBox.shrink(),
              ])
          else ...[
            FocusApps(apps: value.apps, selected: selected),
            SectionCard(icon: Icons.timer_outlined, title: 'Study duration', children: [
              DurationDial(minutes: minutes),
              SettingsDetailRow(
                title: 'Strict focus mode',
                subtitle: !value.secure
                  ? 'Set a screen lock on your phone to use this option.'
                  : _strictDescription,
                trailing: Switch(value: value.commitment,
                  onChanged: value.secure || value.commitment
                    ? (on) => _run('commitment', on: on) : null),
              ),
              if (value.schedule >= 0)
                const Text('Daily schedule uses these apps.'),
              FilledButton.icon(onPressed: value.enabled ? () => _run('start') : null,
                icon: const Icon(Icons.play_arrow_rounded), label: Text(value.commitment ? 'Start strict focus' : 'Start focus')),
              TextButton(onPressed: value.enabled ? () => _schedule(value) : null,
                child: Text(value.schedule < 0 ? 'Set daily schedule' : 'Update daily schedule')),
            ]),
          ],
          if (value.schedule >= 0)
            SectionCard(icon: Icons.schedule, title: 'Daily schedule', children: [
              Text('Every day at ${_time(value.schedule).format(context)} · ${focusDuration(value.dailyMinutes)}',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
              Text(value.selected.map((id) => value.apps[id] ?? id).join(' · '),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
              if (!value.active)
                TextButton(onPressed: () => _run('cancelSchedule'), child: const Text('Remove schedule')),
            ]),
          AnimatedBuilder(animation: Listenable.merge([grove, growthClock]), builder: (_, __) {
            final view = GrovePresentation(grove.value, projectedMs: growthClock.value);
            void open() async {
              await _run('status');
              if (!mounted) return;
              Navigator.of(context).push<void>(MaterialPageRoute(
                builder: (_) => GroveScreen(state: grove, growth: growthClock,
                  onCare: (action) => _run(action))));
            }
            return SectionCard(icon: Icons.forest_outlined, title: 'My grove · ${view.trees}',
              onHeaderTap: open, trailing: const Icon(Icons.chevron_right), children: [
                InkWell(onTap: open, borderRadius: BorderRadius.circular(14),
                  child: ClipRRect(borderRadius: BorderRadius.circular(14),
                    child: SizedBox(height: 144, child: LayoutBuilder(builder: (_, box) =>
                      GroveScene(presentation: view, plot: view.plots - 1,
                        canopy: 144, viewportWidth: box.maxWidth))))),
                GroveGrowthSummary(presentation: view),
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
  const _Countdown({super.key, required this.deadline, required this.duration, required this.resting,
    required this.grove, required this.growth});
  final bool resting;
  final int deadline, duration;
  final ValueNotifier<GroveState> grove;
  final ValueListenable<int> growth;

  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown> with WidgetsBindingObserver {
  Timer? ticker;
  final seconds = ValueNotifier(0);
  bool visible = false, resumed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    visible = TickerMode.of(context);
    _sync();
  }

  @override
  void didUpdateWidget(_Countdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deadline != widget.deadline || oldWidget.duration != widget.duration) _sync();
  }

  void _sync() {
    ticker?.cancel();
    if (!visible || !resumed) return;
    final ms = widget.deadline - DateTime.now().millisecondsSinceEpoch;
    seconds.value = ms <= 0 ? 0 : (ms + 999) ~/ 1000;
    if (ms > 0) ticker = Timer(Duration(milliseconds: (ms - 1) % 1000 + 1), _sync);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    resumed = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ticker?.cancel();
    seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(child: SizedBox.square(
      dimension: 218,
      child: Stack(alignment: Alignment.center, children: [
        Positioned.fill(child: RepaintBoundary(child: ValueListenableBuilder<int>(
          valueListenable: seconds,
          builder: (_, s, __) => TweenAnimationBuilder<double>(
            duration: const Duration(milliseconds: 650), curve: Curves.easeOut,
            tween: Tween<double>(end: (1 - s * 1000 / widget.duration).clamp(0.0, 1.0).toDouble()),
            builder: (_, progress, __) => FocusProgressRing(progress: progress)),
        ))),
        Column(mainAxisSize: MainAxisSize.min, children: [
          if (widget.resting) Icon(Icons.coffee_rounded, size: 52, color: colors.primary)
          else SizedBox(width: 160, child: AnimatedBuilder(
            animation: Listenable.merge([widget.grove, widget.growth]),
            builder: (_, __) {
              final view = GrovePresentation(widget.grove.value, projectedMs: widget.growth.value);
              return FocusTree(key: ValueKey(view.trees), progress: view.fraction,
                health: view.state.health, seed: view.trees + 17, height: 78);
            })),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 30),
            child: RepaintBoundary(child: ValueListenableBuilder<int>(
              valueListenable: seconds, builder: (context, s, _) => FittedBox(child: Text(
                s >= 3600
                  ? '${s ~/ 3600}:${(s ~/ 60 % 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}'
                  : '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}',
                style: Theme.of(context).textTheme.displayMedium?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()])))))),
        ]),
      ]),
    ));
  }
}
