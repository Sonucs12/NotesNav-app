import 'package:flutter/material.dart';

import '../../ui/widgets/page_body.dart';
import '../../ui/widgets/section_card.dart';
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
    appBar: AppBar(title: const Text('My grove')),
    body: SafeArea(top: false, child: ValueListenableBuilder<GroveState>(
      valueListenable: widget.state, builder: (context, grove, _) {
        final colors = Theme.of(context).colorScheme;
        final trees = grove.trees;
        return PageBody(title: 'My grove', showTitle: false, children: [
          Row(children: [
            Expanded(child: Text(trees == 1 ? '1 tree' : '$trees trees',
              style: Theme.of(context).textTheme.headlineSmall)),
            Text(grove.status, style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: grove.health < 65 ? colors.tertiary : colors.primary)),
          ]),
          ClipRRect(borderRadius: BorderRadius.circular(22), child: SizedBox(height: 206,
            child: PageView.builder(controller: pages, itemCount: grove.plots,
              onPageChanged: (index) => plot.value = index,
              itemBuilder: (_, index) => FocusTree(
                key: ValueKey((index, trees, grove.drops, grove.feed, grove.health, effect)),
                progress: 1, count: grove.inPlot(index), landscape: true,
                health: grove.health, effect: index == plot.value ? effect : null),
            ))),
          if (grove.plots > 1)
            ValueListenableBuilder<int>(valueListenable: plot, builder: (_, index, __) =>
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                IconButton(tooltip: 'Previous plot', onPressed: index > 0 ? () => _move(index - 1) : null,
                  icon: const Icon(Icons.chevron_left)),
                Text('Plot ${index + 1} of ${grove.plots}'),
                IconButton(tooltip: 'Next plot', onPressed: index + 1 < grove.plots ? () => _move(index + 1) : null,
                  icon: const Icon(Icons.chevron_right)),
              ])),
          Text(grove.advice),
          if (trees > 0)
            SectionCard(icon: Icons.eco_outlined, title: 'Grove health', children: [
              _Meter('Health', grove.health, colors.primary),
              _Meter('Water', grove.water, const Color(0xff499fd9)),
              _Meter('Nutrients', grove.nutrients, const Color(0xffcc9741)),
              FilledButton.tonalIcon(onPressed: grove.canWater ? () => _care('water') : null,
                icon: const Icon(Icons.water_drop_outlined), label: Text('Water · ${grove.drops} left')),
              FilledButton.tonalIcon(onPressed: grove.canFeed ? () => _care('feed') : null,
                icon: const Icon(Icons.grass_rounded), label: Text('Add nutrients · ${grove.feed} left')),
              const Text('Each use restores up to 25 points. Full meters need no supplies.'),
            ]),
          SectionCard(icon: Icons.forest_outlined, title: 'Lifetime progress', children: [
            Text('Completed timers · $trees'),
            Text('Ended early · ${grove.unfinished}'),
            Text('${GroveState.plotSize - trees % GroveState.plotSize} more to fill a plot of nine.'),
          ]),
          const SectionCard(icon: Icons.lightbulb_outline, title: 'How your grove grows', children: [
            Text('Finish a timer to grow one tree and earn one water drop and one nutrient pack. '
              'New growth uses 5 water and 3 nutrient points.'),
            Text('Ending early weakens existing trees. Leaves can fall, but planted trees stay. '
              'Breaks, blocked openings and days away do no damage.'),
            Text('Saved on this device. Clearing app data or uninstalling removes your grove.'),
          ]),
        ]);
      },
    )),
  );
}

class _Meter extends StatelessWidget {
  const _Meter(this.label, this.amount, this.color);
  final String label;
  final int amount;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(spacing: 6, children: [
    Row(children: [Expanded(child: Text(label)), Text('$amount%')]),
    TweenAnimationBuilder<double>(
      tween: Tween(end: amount / 100), duration: const Duration(milliseconds: 450),
      builder: (_, value, __) => LinearProgressIndicator(
        value: value, color: color, minHeight: 8, borderRadius: BorderRadius.circular(8),
        semanticsLabel: label)),
  ]);
}
