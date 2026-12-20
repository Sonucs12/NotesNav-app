import 'package:flutter/material.dart';

import 'focus_insights.dart' show usageTime;
import 'focus_tree.dart';
import 'grove_state.dart';

class GroveScreen extends StatefulWidget {
  const GroveScreen({super.key, required this.state, required this.onCare});
  final ValueNotifier<GroveState> state;
  final Future<void> Function(String) onCare;

  @override
  State<GroveScreen> createState() => _GroveScreenState();
}

class _GroveScreenState extends State<GroveScreen> {
  late final pages = PageController(initialPage: widget.state.value.plots - 1);
  late final plot = ValueNotifier<int>(widget.state.value.plots - 1);
  bool busy = false;
  String? effect;

  @override
  void dispose() {
    pages.dispose();
    plot.dispose();
    super.dispose();
  }

  Future<void> _care(String action) async {
    if (busy) return;
    busy = true;
    final before = widget.state.value;
    if (action == 'water' ? !before.canWater : !before.canFeed) {
      busy = false;
      return;
    }
    try {
      await widget.onCare(action);
      if (!mounted) return;
      final after = widget.state.value;
      if (before.drops > after.drops || before.feed > after.feed) {
        setState(() => effect = action);
      }
    } finally {
      busy = false;
    }
  }

  void _move(int page) => pages.animateToPage(page,
    duration: const Duration(milliseconds: 300), curve: Curves.easeOut);

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('My grove'), backgroundColor: const Color(0xff123443),
      foregroundColor: Colors.white, surfaceTintColor: Colors.transparent),
    body: ValueListenableBuilder<GroveState>(
      valueListenable: widget.state, builder: (context, grove, _) {
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final trees = grove.trees;
        final height = (MediaQuery.sizeOf(context).height * .38).clamp(220.0, 430.0).toDouble();
        Widget heading(String label) => Text(label, textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold));
        return SingleChildScrollView(padding: EdgeInsets.zero, child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(height: height, child: PageView.builder(
              controller: pages, itemCount: grove.plots,
              onPageChanged: (index) => plot.value = index,
              itemBuilder: (_, index) => FocusTree(
                key: ValueKey((index, trees, grove.drops, grove.feed, grove.health, effect)),
                progress: 1, count: grove.inPlot(index), landscape: true,
                health: grove.health, effect: index == plot.value ? effect : null),
            )),
            if (grove.plots > 1)
              ValueListenableBuilder<int>(valueListenable: plot, builder: (_, index, __) =>
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  IconButton(tooltip: 'Previous plot', onPressed: index > 0 ? () => _move(index - 1) : null,
                    icon: const Icon(Icons.chevron_left)),
                  Text('Plot ${index + 1} of ${grove.plots}'),
                  IconButton(tooltip: 'Next plot', onPressed: index + 1 < grove.plots ? () => _move(index + 1) : null,
                    icon: const Icon(Icons.chevron_right)),
                ]))
            else const SizedBox(height: 18),
            heading('${trees == 1 ? '1 tree' : '$trees trees'} · ${grove.status}'),
            const SizedBox(height: 6),
            Text(grove.advice, textAlign: TextAlign.center),
            if (trees > 0) ...[
              const SizedBox(height: 18),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: _Meter('Health', grove.health, colors.primary)),
                Expanded(child: _Meter('Water', grove.water, const Color(0xff499fd9))),
                Expanded(child: _Meter('Nutrients', grove.nutrients, const Color(0xffcc9741))),
              ]),
              const SizedBox(height: 16),
              Wrap(alignment: WrapAlignment.center, spacing: 12, runSpacing: 4, children: [
                FilledButton.tonalIcon(onPressed: grove.canWater ? () => _care('water') : null,
                  icon: const Icon(Icons.water_drop_outlined), label: Text('Water · ${grove.drops} left')),
                FilledButton.tonalIcon(onPressed: grove.canFeed ? () => _care('feed') : null,
                  icon: const Icon(Icons.grass_rounded), label: Text('Add nutrients · ${grove.feed} left')),
              ]),
            ],
            const Divider(height: 36),
            heading('Social time today'),
            const SizedBox(height: 10),
            if (grove.tracked) ...[
              Text('${grove.points} points', textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: grove.points > 120 ? colors.error : colors.primary)),
              const SizedBox(height: 6),
            ],
            Text(grove.outlook, textAlign: TextAlign.center),
            if (grove.tracked) ...[
              const SizedBox(height: 16),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final (i, name) in ['Instagram', 'Snapchat', 'Facebook', 'Other'].indexed)
                  Expanded(child: _Stat(name, usageTime(grove.social[i]))),
              ]),
            ],
            const Divider(height: 36),
            heading('Lifetime progress'),
            const SizedBox(height: 14),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: _Stat('Focus trees', '${grove.completed}')),
              Expanded(child: _Stat('Low-use trees', '${grove.greenDays}')),
              Expanded(child: _Stat('Ended early', '${grove.unfinished}')),
            ]),
            const Divider(height: 36),
            heading('How your grove grows'),
            const SizedBox(height: 12),
            const Text('Instagram, Snapchat and Facebook count twice. TikTok, X and Reddit '
              'count once. One regular minute equals one point, rounded up after adding the day’s usage.',
              textAlign: TextAlign.center),
            const SizedBox(height: 12),
            const Text('Up to 60 points earns a tree when the day ends. Over 120 dries the leaves once that day. '
              'Open Focus Mode to catch up on up to seven days with available history.',
              textAlign: TextAlign.center),
            const SizedBox(height: 12),
            const Text('A completed timer grows a tree. Ending early weakens the leaves. '
              'Each tree earns water and nutrients. Each use restores up to 25 points.',
              textAlign: TextAlign.center),
            const SizedBox(height: 12),
            Text('Stored on this device. Clearing app data or uninstalling removes the grove.',
              textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
            SizedBox(height: MediaQuery.paddingOf(context).bottom + 24),
          ],
        ));
      },
    ),
  );
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Column(spacing: 4, children: [
    Text(value, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
    Text(label, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
  ]);
}

class _Meter extends StatelessWidget {
  const _Meter(this.label, this.amount, this.color);
  final String label;
  final int amount;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(spacing: 6, children: [
    SizedBox.square(dimension: 74, child: Stack(alignment: Alignment.center, children: [
      Positioned.fill(child: TweenAnimationBuilder<double>(
        tween: Tween(end: amount / 100), duration: const Duration(milliseconds: 450),
        builder: (_, value, __) => CircularProgressIndicator(
          value: value, color: color, strokeWidth: 6, strokeCap: StrokeCap.round,
          backgroundColor: color.withValues(alpha: .15), semanticsLabel: label))),
      FittedBox(child: Text('$amount%', style: Theme.of(context).textTheme.titleSmall)),
    ])),
    Text(label, textAlign: TextAlign.center),
  ]);
}
