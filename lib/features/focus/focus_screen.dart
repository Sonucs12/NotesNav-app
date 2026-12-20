import 'dart:async';

import 'package:flutter/material.dart';

import '../../ui/widgets/messages.dart';
import '../../ui/widgets/page_body.dart';
import '../../ui/widgets/section_card.dart';
import 'focus_insights.dart';
import 'focus_session.dart';

class StudyFocusScreen extends StatefulWidget {
  const StudyFocusScreen({super.key});

  @override
  State<StudyFocusScreen> createState() => _StudyFocusScreenState();
}

class _StudyFocusScreenState extends State<StudyFocusScreen> with WidgetsBindingObserver {
  FocusSession? session;
  final selected = <String>{};
  final minutes = ValueNotifier(25);
  Timer? boundary;
  bool busy = false, failed = false, foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _run('status');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    boundary?.cancel();
    minutes.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    boundary?.cancel();
    if (foreground) _run('status');
  }

  Future<void> _run(String action, {int? schedule}) async {
    if (busy || !mounted) return;
    if ((action == 'start' || action == 'schedule') && selected.isEmpty) {
      showMessage(context, 'Choose at least one app.');
      return;
    }
    busy = true;
    try {
      final value = await FocusSession.request(action,
        apps: selected, minutes: minutes.value, schedule: schedule);
      if (!mounted) return;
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
      appBar: AppBar(title: const Text('Focus Mode')),
      body: SafeArea(top: false, child: value == null
        ? Center(child: failed
            ? TextButton(onPressed: () => _run('status'), child: const Text('Retry Focus Mode'))
            : const CircularProgressIndicator())
        : PageBody(title: 'Focus Mode', showTitle: false, children: [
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
                  duration: value.resting ? 300000 : value.sessionMs),
                Text(value.selected.map((id) => value.apps[id] ?? id).join(' · ')),
                if (value.resting)
                  const Text('The study timer continues. Restrictions resume on the next app opening.'),
                Wrap(spacing: 8, children: [
                  FilledButton.tonal(onPressed: () => _run(value.resting ? 'resume' : 'break'),
                    child: Text(value.resting ? 'Resume now' : '5 min break')),
                  TextButton(onPressed: () => _run('end'), child: const Text('End session')),
                ]),
              ])
          else ...[
            SectionCard(icon: Icons.apps_rounded, title: 'Apps to pause', children: [
              const Text('Opening a selected app returns you to Home. Choose from supported apps.'),
              Wrap(spacing: 8, children: [
                for (final app in value.apps.entries)
                  _AppChoice(key: ValueKey(app.key), app: app, selected: selected),
              ]),
            ]),
            SectionCard(icon: Icons.timer_outlined, title: 'Study duration', children: [
              _DurationPicker(minutes: minutes),
              if (value.schedule >= 0)
                const Text('Your app choices also apply to the daily schedule when you start.'),
              FilledButton.icon(onPressed: value.enabled ? () => _run('start') : null,
                icon: const Icon(Icons.play_arrow_rounded), label: const Text('Start focus')),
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
          FocusInsights(key: const ValueKey('insights'), session: value),
          if (value.enabled)
            TextButton(onPressed: () => _run('settings'), child: const Text('Manage accessibility access')),
        ])),
    );
  }
}

class _AppChoice extends StatefulWidget {
  const _AppChoice({super.key, required this.app, required this.selected});
  final MapEntry<String, String> app;
  final Set<String> selected;

  @override
  State<_AppChoice> createState() => _AppChoiceState();
}

class _AppChoiceState extends State<_AppChoice> {
  @override
  Widget build(BuildContext context) => FilterChip(
    label: Text(widget.app.value),
    selected: widget.selected.contains(widget.app.key),
    onSelected: (on) => setState(() {
      if (on) {
        widget.selected.add(widget.app.key);
      } else {
        widget.selected.remove(widget.app.key);
      }
    }),
  );
}

class _DurationPicker extends StatelessWidget {
  const _DurationPicker({required this.minutes});
  final ValueNotifier<int> minutes;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: minutes,
    builder: (context, value, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, children: [
        for (final duration in [25, 45, 60, 120])
          ChoiceChip(label: Text('$duration min'), selected: value == duration,
            onSelected: (_) => minutes.value = duration),
      ]),
      Row(children: [
        Text('$value min'),
        Expanded(child: Slider(min: 1, max: 240, divisions: 239, value: value.toDouble(),
          label: '$value min', onChanged: (v) => minutes.value = v.round())),
      ]),
    ]),
  );
}

class _Countdown extends StatefulWidget {
  const _Countdown({super.key, required this.deadline, required this.duration});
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
      dimension: 180,
      child: Stack(alignment: Alignment.center, children: [
        Positioned.fill(child: CircularProgressIndicator(
          value: (1 - ms / widget.duration).clamp(0.0, 1.0).toDouble(),
          backgroundColor: colors.surfaceContainerHighest,
          strokeWidth: 11, strokeCap: StrokeCap.round,
          semanticsLabel: 'Elapsed time',
        )),
        Padding(padding: const EdgeInsets.all(18), child: FittedBox(child: Text(
          '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
          style: Theme.of(context).textTheme.displayMedium?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()])))),
      ]),
    )));
  }
}
