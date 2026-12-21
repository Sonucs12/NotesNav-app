import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ui/widgets/section_card.dart';
import 'focus_session.dart';
import 'focus_controls.dart' show FocusedApps;
import 'focus_icon.dart';
import 'grove_state.dart';
import 'visible_progress.dart';

String usageTime(int ms) {
  if (ms <= 0) return '0 min';
  if (ms < 60000) return '<1 min';
  final minutes = ms ~/ 60000;
  if (minutes < 60) return '$minutes min';
  return '${minutes ~/ 60}h ${minutes % 60}m';
}

typedef _Entry = ({String name, String? id, int ms});
const _colors = [
  Color(0xff2da58c), Color(0xff6886e7), Color(0xffde8c43),
  Color(0xffbe78c4), Color(0xffdd677a), Color(0xff8496a8),
];

class FocusInsights extends StatefulWidget {
  const FocusInsights({super.key, required this.session, this.onGrove});
  final ValueChanged<GroveState>? onGrove;
  final FocusSession session;

  @override
  State<FocusInsights> createState() => _FocusInsightsState();
}

class _FocusInsightsState extends State<FocusInsights> with WidgetsBindingObserver {
  static const channel = MethodChannel('notesnav/usage');
  List<_Entry>? entries;
  bool loading = true, failed = false, expanded = false;
  int request = 0;
  int day = DateTime.now().day;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void didUpdateWidget(FocusInsights oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (day != DateTime.now().day) _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _load() async {
    final id = ++request;
    day = DateTime.now().day;
    try {
      final result = await channel.invokeMethod<dynamic>(widget.onGrove == null ? 'today' : 'report')
          .timeout(const Duration(seconds: 15));
      if (!mounted || id != request) return;
      final List? rows = result is Map ? result['rows'] as List? : result as List?;
      if (result is Map) widget.onGrove?.call(GroveState(result['grove'] as Map));
      final next = rows?.map((row) => (id: row['id'] as String?, name: row['name'] as String, ms: row['ms'] as int)).toList();
      if (!loading && !failed && listEquals(entries, next)) return;
      setState(() {
        entries = next;
        loading = failed = false;
      });
    } catch (_) {
      if (mounted && id == request) setState(() {
        failed = true;
        loading = false;
      });
    }
  }

  Future<void> _settings() async {
    final allow = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('Show time by app?'),
      content: const Text('With Usage Access, NotesNav reads app activity and screen events '
        'to estimate screen time and update your grove with up to seven previous days of social app use. '
        'Daily totals stay on your device. '
        'You can turn off access in Android Settings anytime.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Open settings')),
      ],
    ));
    if (!mounted || allow != true) return;
    try {
      await channel.invokeMethod<void>('settings');
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Open Usage Access in Android Settings.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = entries;
    final total = rows?.fold<int>(0, (sum, row) => sum + row.ms) ?? 0;
    final session = widget.session;
    final blocked = session.blockedApps;
    final times = <String, int>{
      if (rows != null && !failed && blocked.isNotEmpty)
        for (final row in rows)
          if (row.id != null && blocked.contains(row.id)) row.id!: row.ms,
    };
    final showTimes = rows != null && !failed && !loading;
    return SectionCard(icon: Icons.donut_large_rounded, title: 'Today',
      children: [
        _StudyTotal(session: session),
        const SizedBox(height: 10),
        Center(child: DecoratedBox(decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primaryContainer,
          borderRadius: BorderRadius.circular(24)),
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text('Blocked today · ${session.attempts}', textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500,
                color: Theme.of(context).colorScheme.onPrimaryContainer))))),
        if (blocked.isNotEmpty)
          SectionCardRows(children: [
            FocusedApps(selected: blocked, apps: {
              for (final id in blocked)
                id: showTimes
                  ? '${session.apps[id] ?? id} · ${usageTime(times[id] ?? 0)}'
                  : session.apps[id] ?? id,
            }),
          ]),
        const SizedBox(height: 10),
        if (loading) const Text('Checking usage access…')
        else if (failed) TextButton(onPressed: _load, child: const Text('Could not load usage. Retry'))
        else if (rows == null) ...[
          const Text('See how much time you spent in each app today.'),
          OutlinedButton(onPressed: _settings, child: const Text('Enable usage access')),
        ] else if (total == 0) const Text('No screen time recorded yet.')
        else ...[
          Center(child: VisibleProgress(value: 1,
            builder: (_, progress, child) => CustomPaint(
              painter: _UsageRing(rows, total, progress), child: child),
            child: SizedBox.square(dimension: 192, child: Center(child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 26),
              child: FittedBox(child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(usageTime(total), style: Theme.of(context).textTheme.headlineMedium),
                const Text('Screen time'),
              ])),
            ))),
          )),
          for (final (i, row) in rows.take(expanded ? rows.length : 5).indexed)
            _UsageRow(row, total, _colors[math.min(i, 5)]),
          if (rows.length > 5) ...[
            if (!expanded)
              _UsageRow((id: null, name: 'Other apps', ms: rows.skip(5).fold<int>(0, (v, r) => v + r.ms)),
                total, _colors.last),
            TextButton(onPressed: () => setState(() => expanded = !expanded),
              child: Text(expanded ? 'Show less' : 'Show all ${rows.length} apps')),
          ],
          Text('Estimated foreground time. Study sessions can overlap screen time.',
            style: Theme.of(context).textTheme.bodySmall),
        ],
      ]);
  }
}

class _UsageRow extends StatelessWidget {
  const _UsageRow(this.row, this.total, this.color);
  final _Entry row;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(spacing: 6, children: [
    Row(spacing: 8, children: [
      CircleAvatar(radius: 5, backgroundColor: color),
      if (row.id != null) FocusIcon(row.id!),
      Expanded(child: Text(row.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
      Text(usageTime(row.ms)),
    ]),
    VisibleProgress(value: row.ms / total,
      builder: (_, value, __) => LinearProgressIndicator(value: value, color: color,
        borderRadius: BorderRadius.circular(6), minHeight: 5)),
  ]);
}

class _UsageRing extends CustomPainter {
  _UsageRing(this.rows, this.total, this.progress);
  final double progress;
  final List<_Entry> rows;
  final int total;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(10);
    final paint = Paint()..style = PaintingStyle.stroke..strokeWidth = 16;
    final values = [for (final row in rows.take(5)) row.ms];
    if (rows.length > 5) values.add(total - values.reduce((a, b) => a + b));
    var start = -math.pi / 2;
    for (final (i, ms) in values.indexed) {
      final arc = 2 * math.pi * ms / total;
      final gap = values.length == 1 ? 0.0 : math.min(.035, arc * .12);
      paint.color = _colors[i];
      canvas.drawArc(rect, start + gap / 2, (arc - gap) * progress, false, paint);
      start += arc;
    }
  }

  @override
  bool shouldRepaint(_UsageRing oldDelegate) => oldDelegate.rows != rows || oldDelegate.progress != progress;
}

class _StudyTotal extends StatefulWidget {
  const _StudyTotal({required this.session});
  final FocusSession session;

  @override
  State<_StudyTotal> createState() => _StudyTotalState();
}

class _StudyTotalState extends State<_StudyTotal> with WidgetsBindingObserver {
  Timer? timer;
  late int elapsed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) timer?.cancel();
  }

  @override
  void didUpdateWidget(_StudyTotal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.session != oldWidget.session) _sync();
  }

  void _sync() {
    timer?.cancel();
    final session = widget.session;
    elapsed = session.studyMs;
    if (!session.active || session.resting) return;
    final start = DateTime.now().millisecondsSinceEpoch;
    void schedule() {
      timer = Timer(Duration(milliseconds: 60000 - elapsed % 60000), () {
        final now = DateTime.now().millisecondsSinceEpoch;
        final until = now < session.end ? now : session.end;
        setState(() => elapsed = session.studyMs + (until - start));
        if (now < session.end) schedule();
      });
    }
    schedule();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Study time · ${usageTime(elapsed)}', style: Theme.of(context).textTheme.titleLarge),
      const Text('Focus sessions excluding breaks'),
    ]);
}
