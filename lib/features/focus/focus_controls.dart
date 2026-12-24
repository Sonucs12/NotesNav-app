import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import 'focus_icon.dart';
import 'focus_session.dart';

class FocusedApps extends StatelessWidget {
  const FocusedApps({super.key, required this.apps, required this.selected, this.onTap, this.breaks = const {}});
  final Map<String, String> apps;
  final Set<String> selected;
  final ValueChanged<String>? onTap;
  final Map<String, FocusAppBreak> breaks;

  @override
  Widget build(BuildContext context) {
    return Center(child: SingleChildScrollView(
      scrollDirection: Axis.horizontal, padding: EdgeInsets.zero,
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(mainAxisSize: MainAxisSize.min, spacing: 8,
          children: [
            for (final id in selected)
              _FocusAppPill(key: ValueKey(id), id: id, name: apps[id] ?? id,
                rest: breaks[id], onTap: onTap == null ? null : () => onTap!(id)),
          ])),
    ));
  }
}

class _FocusAppPill extends StatefulWidget {
  const _FocusAppPill({super.key, required this.id, required this.name,
    this.rest, this.onTap});
  final String id, name;
  final FocusAppBreak? rest;
  final VoidCallback? onTap;

  @override
  State<_FocusAppPill> createState() => _FocusAppPillState();
}

class _FocusAppPillState extends State<_FocusAppPill> with WidgetsBindingObserver {
  Timer? tick;
  int now = DateTime.now().millisecondsSinceEpoch;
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
  void didUpdateWidget(_FocusAppPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rest?.until != widget.rest?.until) _sync();
  }

  void _sync() {
    tick?.cancel();
    now = DateTime.now().millisecondsSinceEpoch;
    final left = (widget.rest?.until ?? 0) - now;
    if (visible && resumed && left > 0) {
      tick = Timer(Duration(milliseconds: (left - 1) % 1000 + 1), () {
        if (mounted) setState(_sync);
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    resumed = state == AppLifecycleState.resumed;
    if (mounted) setState(_sync);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final rest = widget.rest;
    final remaining = rest?.secondsLeft(now) ?? 0;
    final onBreak = remaining > 0;
    final clock = '${remaining ~/ 60}:${(remaining % 60).toString().padLeft(2, '0')}';
    return Semantics(
      button: widget.onTap != null,
      label: onBreak ? '${widget.name}, break, $clock remaining' : widget.name,
      child: InkWell(onTap: widget.onTap, borderRadius: BorderRadius.circular(24),
        child: CustomPaint(
          foregroundPainter: onBreak ? _BreakBorder(rest!.fractionLeft(now),
            colors.tertiary, colors.tertiary.withValues(alpha: .20)) : null,
          child: DecoratedBox(decoration: BoxDecoration(
            color: (onBreak ? colors.tertiary : colors.primary).withValues(alpha: .10),
            borderRadius: BorderRadius.circular(24)),
            child: Padding(padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
              child: Row(mainAxisSize: MainAxisSize.min, spacing: 7, children: [
                FocusIcon(widget.id, size: 26),
                Text(widget.name, maxLines: 1, textAlign: TextAlign.center,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: onBreak ? colors.tertiary : colors.primary)),
                if (onBreak)
                  Text(clock, key: ValueKey('break-clock-${widget.id}'),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.tertiary,
                      fontFeatures: const [FontFeature.tabularFigures()])),
              ]))))));
  }
}

class _BreakBorder extends CustomPainter {
  const _BreakBorder(this.fraction, this.accent, this.track);
  final double fraction;
  final Color accent, track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(1);
    final path = Path()..addRRect(RRect.fromRectAndRadius(rect,
      Radius.circular(rect.height / 2)));
    final metric = path.computeMetrics().first;
    final pen = Paint()..style = PaintingStyle.stroke..strokeWidth = 2
      ..strokeCap = StrokeCap.round..color = track;
    canvas.drawPath(path, pen);
    canvas.drawPath(metric.extractPath(0, metric.length * fraction), pen..color = accent);
  }

  @override
  bool shouldRepaint(_BreakBorder old) =>
      old.fraction != fraction || old.accent != accent || old.track != track;
}

class FocusApps extends StatefulWidget {
  const FocusApps({super.key, required this.apps, required this.selected});
  final Map<String, String> apps;
  final Set<String> selected;

  @override
  State<FocusApps> createState() => _FocusAppsState();
}

class _FocusAppsState extends State<FocusApps> {
  late final Future<Map<String, Uint8List>> icons;
  late final count = ValueNotifier(widget.selected.length);

  @override
  void initState() {
    super.initState();
    FocusIcon.reset();
    icons = _load();
  }

  Future<Map<String, Uint8List>> _load() async {
    final ids = widget.apps.keys.toList();
    final bytes = await Future.wait(ids.map(FocusIcon.load));
    return {
      for (final (i, id) in ids.indexed)
        if (bytes[i] != null) id: bytes[i]!,
    };
  }

  @override
  void dispose() {
    count.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(spacing: 12, children: [
    Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Row(children: [
      Expanded(child: Text('Apps to pause', style: Theme.of(context).textTheme.titleMedium)),
      ValueListenableBuilder<int>(valueListenable: count, builder: (_, n, __) =>
        Text('$n selected', style: TextStyle(color: Theme.of(context).colorScheme.primary))),
    ])),
    SizedBox(height: 98, child: FutureBuilder<Map<String, Uint8List>>(
      future: icons,
      builder: (_, snapshot) {
        final installed = snapshot.data;
        if (installed == null) return const Center(child: Text('Loading apps…'));
        final ids = widget.apps.keys.where((id) =>
          installed.containsKey(id) || widget.selected.contains(id)).toList();
        if (ids.isEmpty) return const Center(child: Text('No supported apps installed.'));
        return ListView.builder(
          scrollDirection: Axis.horizontal, padding: EdgeInsets.zero,
          itemExtent: 88, itemCount: ids.length,
          itemBuilder: (context, i) {
            final id = ids[i];
            return _Choice(key: ValueKey(id), id: id, name: widget.apps[id]!,
              image: installed[id], selected: widget.selected,
              onChange: () => count.value = widget.selected.length);
          });
      },
    )),
  ]);
}

class _Choice extends StatefulWidget {
  const _Choice({super.key, required this.id, required this.name, required this.image,
    required this.selected, required this.onChange});
  final String id, name;
  final Uint8List? image;
  final Set<String> selected;
  final VoidCallback onChange;

  @override
  State<_Choice> createState() => _ChoiceState();
}

class _ChoiceState extends State<_Choice> {
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final on = widget.selected.contains(widget.id);
    return Semantics(selected: on, button: true, child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () {
        setState(() {
          if (on) {
            widget.selected.remove(widget.id);
          } else {
            widget.selected.add(widget.id);
          }
        });
        widget.onChange();
      },
      child: Column(spacing: 6, children: [
        Stack(children: [
          AnimatedContainer(duration: const Duration(milliseconds: 140),
            width: 64, height: 64, alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle,
              color: on ? colors.primaryContainer : colors.surfaceContainerHigh,
              border: Border.all(width: 2, color: on ? colors.primary : Colors.transparent)),
            child: FocusIcon(widget.id, size: 46, image: widget.image)),
          if (on) Positioned(right: 0, bottom: 0, child: CircleAvatar(
            radius: 10, backgroundColor: colors.primary,
            child: Icon(Icons.check_rounded, size: 16, color: colors.onPrimary))),
        ]),
        Text(widget.name, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelMedium),
      ]),
    ));
  }
}

const maxFocusMinutes = 5 * 60;

String focusDuration(int minutes) {
  if (minutes < 60) return '$minutes min';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return rest == 0 ? '${hours}h' : '${hours}h ${rest}min';
}

class DurationDial extends StatelessWidget {
  const DurationDial({super.key, required this.minutes});
  final ValueNotifier<int> minutes;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: minutes,
    builder: (context, value, _) {
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      void change(int n) {
        final next = n.clamp(1, maxFocusMinutes).toInt();
        if (minutes.value == next) return;
        minutes.value = next;
        if (next % 5 == 0) HapticFeedback.selectionClick();
      }
      return Column(spacing: 6, children: [
        SizedBox.square(dimension: 232, child: LayoutBuilder(builder: (context, constraints) {
          final size = constraints.biggest;
          return Stack(alignment: Alignment.center, children: [
            Positioned.fill(child: Semantics(label: 'Study duration', value: '$value minutes',
              increasedValue: value < maxFocusMinutes ? '${value + 1} minutes' : null,
              decreasedValue: value > 1 ? '${value - 1} minutes' : null,
              onIncrease: value < maxFocusMinutes ? () => change(value + 1) : null,
              onDecrease: value > 1 ? () => change(value - 1) : null,
              child: _DialInput(size: size, onChange: change,
                child: CustomPaint(key: const ValueKey('duration-ring'),
                  painter: _Dial(value, colors.primary, colors.surfaceContainerHighest, size))))),
            IgnorePointer(child: SizedBox(width: 132, child: FittedBox(fit: BoxFit.scaleDown,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.timer_outlined, color: colors.primary),
                Text(value < 60 ? '$value' : focusDuration(value), style: theme.textTheme.displayMedium?.copyWith(
                  fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()])),
                if (value < 60) const Text('min'),
              ])))),
            Positioned(bottom: 0, child: Row(spacing: 6, children: [
              IconButton.filledTonal(tooltip: 'Subtract one minute',
                onPressed: value > 1 ? () => change(value - 1) : null,
                icon: const Icon(Icons.remove_rounded)),
              IconButton.filledTonal(tooltip: 'Add one minute',
                onPressed: value < maxFocusMinutes ? () => change(value + 1) : null,
                icon: const Icon(Icons.add_rounded)),
            ])),
          ]);
        })),
        Row(spacing: 4, children: [
          for (final n in [25, 45, 60, 120])
            Expanded(child: TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero,
                backgroundColor: n == value ? colors.primaryContainer : colors.surfaceContainerHigh,
                foregroundColor: n == value ? colors.onPrimaryContainer : colors.onSurface),
              onPressed: () => change(n),
              child: FittedBox(child: Text(focusDuration(n))))),
        ]),
      ]);
    });
}

// Only the painted arc claims a gesture. The centre still scrolls the page.
class _DialInput extends StatefulWidget {
  const _DialInput({required this.size, required this.onChange, required this.child});
  final Size size;
  final ValueChanged<int> onChange;
  final Widget child;

  @override
  State<_DialInput> createState() => _DialInputState();
}

class _DialInputState extends State<_DialInput> {
  int? pointer;
  double angle = 0, last = 0;

  void _track(PointerEvent event) {
    final vector = event.localPosition - widget.size.center(Offset.zero);
    if (event is PointerDownEvent) {
      if (pointer != null) return;
      pointer = event.pointer;
      angle = (vector.direction - _Dial.start) % (2 * math.pi);
      if (angle > _Dial.sweep) {
        angle = angle > (_Dial.sweep + 2 * math.pi) / 2 ? 0 : _Dial.sweep;
      }
    } else {
      if (event.pointer != pointer || vector.distance < widget.size.shortestSide * .22) return;
      final delta = vector.direction - last;
      angle = (angle + math.atan2(math.sin(delta), math.cos(delta)))
          .clamp(0.0, _Dial.sweep).toDouble();
    }
    last = vector.direction;
    widget.onChange(1 + (angle * (maxFocusMinutes - 1) / _Dial.sweep).round());
  }

  void _release(PointerEvent event) {
    if (event.pointer == pointer) pointer = null;
  }

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    behavior: HitTestBehavior.deferToChild,
    gestures: {
      EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
        () => EagerGestureRecognizer(), (_) {}),
    },
    child: Listener(onPointerDown: _track, onPointerMove: _track,
      onPointerUp: _release, onPointerCancel: _release,
      child: RepaintBoundary(child: widget.child)),
  );
}

class FocusProgressRing extends StatelessWidget {
  const FocusProgressRing({super.key, required this.progress});
  final double progress;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(label: 'Elapsed time', value: '${(progress * 100).floor()}%',
      child: CustomPaint(painter: _ProgressArc(progress, colors.primary,
        colors.surfaceContainerHighest)));
  }
}

void _drawKnob(Canvas canvas, Offset point, Color accent, Color center, double radius) {
  final fill = Paint()..color = accent;
  canvas.drawCircle(point, radius, fill);
  canvas.drawCircle(point, radius * .46, fill..color = center);
}

class _ProgressArc extends CustomPainter {
  const _ProgressArc(this.progress, this.accent, this.track);
  final double progress;
  final Color accent, track;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 10;
    if (radius <= 0) return;
    const start = -math.pi / 2;
    final sweep = 2 * math.pi * progress;
    final pen = Paint()..style = PaintingStyle.stroke..strokeWidth = 11
      ..strokeCap = StrokeCap.round..color = track;
    canvas.drawCircle(center, radius, pen);
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius),
      start, sweep, false, pen..color = accent);
    _drawKnob(canvas, center + Offset.fromDirection(start + sweep, radius), accent, track, 9);
  }

  @override
  bool shouldRepaint(_ProgressArc old) =>
      progress != old.progress || accent != old.accent || track != old.track;
}

class _Dial extends CustomPainter {
  const _Dial(this.minutes, this.accent, this.track, this.size);
  final Size size;

  @override
  bool hitTest(Offset position) {
    final v = position - size.center(Offset.zero);
    final angle = (v.direction - start) % (2 * math.pi);
    return (v.distance - (size.shortestSide / 2 - 16)).abs() <= 28 &&
        (angle <= sweep + .16 || angle >= 2 * math.pi - .16);
  }
  final int minutes;
  final Color accent, track;
  static const start = math.pi * .75;
  static const sweep = math.pi * 1.5;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 16;
    final bounds = Rect.fromCircle(center: center, radius: radius);
    final fraction = (minutes - 1) / (maxFocusMinutes - 1);
    final pen = Paint()..style = PaintingStyle.stroke..strokeCap = StrokeCap.round
      ..strokeWidth = 12..color = track;
    canvas.drawArc(bounds, start, sweep, false, pen);
    canvas.drawArc(bounds, start, sweep * fraction, false, pen..color = accent);
    for (var i = 0; i <= 60; i++) {
      final direction = Offset.fromDirection(start + sweep * i / 60);
      pen..color = i / 60 <= fraction ? accent : accent.withValues(alpha: .35)
        ..strokeWidth = i % 4 == 0 ? 2 : 1;
      canvas.drawLine(center + direction * (radius - 14),
        center + direction * (radius - (i % 4 == 0 ? 23 : 18)), pen);
    }
    final knob = center + Offset.fromDirection(start + sweep * fraction, radius);
    _drawKnob(canvas, knob, accent, track, 13);
  }

  @override
  bool shouldRepaint(_Dial old) =>
      old.minutes != minutes || old.accent != accent || old.track != track;
}
