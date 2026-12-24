import 'package:flutter/material.dart';

import 'focus_insights.dart' show usageTime;
import 'grove_state.dart';

Color groveHealthColor(ColorScheme colors, int health) =>
    health >= 97 ? colors.primary : health >= 65 ? colors.tertiary : colors.error;

/// The same truthful growth metric is shown on the timer card and in the grove.
class GroveGrowthSummary extends StatelessWidget {
  const GroveGrowthSummary({super.key, required this.presentation});
  final GrovePresentation presentation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final state = presentation.state;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
      Row(children: [
        Expanded(child: Text(presentation.stage,
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
        Text('${presentation.currentMinutes} / ${GrovePresentation.matureMinutes} min',
          style: theme.textTheme.labelLarge?.copyWith(color: colors.primary)),
      ]),
      LinearProgressIndicator(
        value: presentation.fraction, minHeight: 7,
        borderRadius: BorderRadius.circular(6),
        semanticsLabel: 'Growth toward a mature oak',
        semanticsValue: '${presentation.currentMinutes} of ${GrovePresentation.matureMinutes} minutes'),
      Text('${presentation.nextStageMinutes - presentation.currentMinutes} min to next growth stage',
        style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
      Row(spacing: 7, children: [
        Icon(Icons.spa_outlined, size: 17, color: groveHealthColor(colors, state.health)),
        Expanded(child: Text('${state.status} · ${state.health}% health',
          style: theme.textTheme.labelLarge?.copyWith(color: groveHealthColor(colors, state.health)))),
      ]),
    ]);
  }
}

class GroveDetails extends StatelessWidget {
  const GroveDetails({super.key, required this.presentation,
    required this.caring, required this.onCare});
  final GrovePresentation presentation;
  final ValueNotifier<bool> caring;
  final ValueChanged<String> onCare;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final state = presentation.state;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
      GroveGrowthSummary(presentation: presentation),
      LinearProgressIndicator(value: state.health / 100, minHeight: 5,
        borderRadius: BorderRadius.circular(6), color: groveHealthColor(colors, state.health),
        semanticsLabel: 'Canopy health', semanticsValue: '${state.health}%'),
      Text(state.advice, style: theme.textTheme.bodyMedium),
      ValueListenableBuilder<bool>(valueListenable: caring, builder: (_, busy, __) =>
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.tonalIcon(
            onPressed: !busy && state.canWater ? () => onCare('water') : null,
            icon: const Icon(Icons.water_drop_outlined),
            label: Text('Water · ${state.drops} left')),
          FilledButton.tonalIcon(
            onPressed: !busy && state.canFeed ? () => onCare('feed') : null,
            icon: const Icon(Icons.grass_rounded),
            label: Text('Nutrients · ${state.feed} left')),
        ])),
      const Divider(height: 1),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: _Stat('Mature trees', '${presentation.trees}')),
        Expanded(child: _Stat('Growth time', usageTime(presentation.growthMs))),
        Expanded(child: _Stat('Completed', '${state.completed}')),
      ]),
      const Divider(height: 1),
      Row(children: [
        Expanded(child: Text('Social time today', style: theme.textTheme.titleMedium)),
        if (state.tracked) Text(usageTime(state.socialMs), style: theme.textTheme.titleMedium),
      ]),
      if (state.tracked) ...[
        LinearProgressIndicator(value: (state.socialMs / 3600000).clamp(0.0, 1.0).toDouble(),
          minHeight: 5, borderRadius: BorderRadius.circular(6),
          color: state.socialMs > 7200000 ? colors.error :
            state.socialMs > 3600000 ? colors.tertiary : colors.primary,
          semanticsLabel: 'Social time against 1-hour daily target'),
        Text('Daily target: 1 hour', style: theme.textTheme.bodySmall),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final (i, name) in ['Instagram', 'Snapchat', 'Facebook', 'Other'].indexed)
            Expanded(child: _Stat(name, usageTime(state.social[i]))),
        ]),
      ],
      Text(state.outlook, style: theme.textTheme.bodyMedium),
      const Divider(height: 1),
      ExpansionTile(tilePadding: EdgeInsets.zero, childrenPadding: EdgeInsets.zero,
        title: const Text('How your grove works'), children: [
          _Rule('Growth', 'Every minute with an active focus timer and no app breaks '
            'grows your current oak. A tree matures after 300 minutes.'),
          _Rule('Breaks and exits', 'Breaks pause growth and cost 1–5 health based on '
            'their chosen length. Releasing an app costs 5 health; ending the timer early costs 8. '
            'Previously earned growth and mature trees stay safe.'),
          _Rule('Recovery', 'Every 30 growth minutes earns a water drop and nutrients, '
            'and restores 2 health. Water restores 6 health; nutrients restore 10.'),
          _Rule('Daily usage', 'A day with at most 1 hour of tracked social use earns care supplies. '
            'Over 2 hours causes a small health loss once that day. Without Usage Access this is skipped.'),
          if (state.legacyTrees > 0)
            _Rule('Your earlier trees', '${state.legacyTrees} previously earned trees were kept. '
              'Growth minutes start from the new system because earlier durations were not recorded.'),
        ]),
      Text('Your grove stays on this device.', style: theme.textTheme.bodySmall),
    ]);
  }
}

class _Rule extends StatelessWidget {
  const _Rule(this.title, this.body);
  final String title, body;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 12),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 4, children: [
      Text(title, style: Theme.of(context).textTheme.titleSmall),
      Text(body, style: Theme.of(context).textTheme.bodyMedium),
    ]));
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
