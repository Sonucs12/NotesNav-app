import 'package:flutter/material.dart';

import '../../ui/screens/guide_screen.dart' show GuideStep;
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
        Expanded(child: Text('Tree growth',
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
        Text('${presentation.currentMinutes} / ${GrovePresentation.matureMinutes} min',
          style: theme.textTheme.labelLarge?.copyWith(color: colors.primary)),
      ]),
      LinearProgressIndicator(
        value: presentation.fraction, minHeight: 7,
        borderRadius: BorderRadius.circular(6),
        semanticsLabel: 'Growth toward a full tree'),
      Text('${usageTime((GrovePresentation.matureMinutes - presentation.currentMinutes) * 60000)} more to grow a full tree',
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
        semanticsLabel: 'Canopy health'),
      Text(state.advice, style: theme.textTheme.bodyMedium),
      ValueListenableBuilder<bool>(valueListenable: caring, builder: (_, busy, __) =>
        // One line on every phone width: each button takes half, the label shrinks if needed.
        Row(spacing: 8, children: [
          for (final (action, icon, text, enabled) in [
            ('water', Icons.water_drop_outlined, 'Water · ${state.drops} left', state.canWater),
            ('feed', Icons.grass_rounded, 'Plant food · ${state.feed} left', state.canFeed),
          ])
            Expanded(child: FilledButton.tonalIcon(
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10)),
              onPressed: !busy && enabled ? () => onCare(action) : null,
              icon: Icon(icon, size: 20),
              label: FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1, softWrap: false)))),
        ])),
      Text('Water restores 6% health · Plant food restores 10%',
        style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: _Stat('Full trees', '${presentation.trees}')),
        Expanded(child: _Stat('Focus time', usageTime((presentation.growthMs - state.socialGrowthMs).clamp(0, presentation.growthMs).toInt()))),
        Expanded(child: _Stat('Sessions done', '${state.completed}')),
      ]),
      if (state.socialGrowthMs > 0)
        Text('Extra growth from less social media: ${usageTime(state.socialGrowthMs)}',
          style: theme.textTheme.bodySmall),
      Row(children: [
        Expanded(child: Text('Social media today', style: theme.textTheme.titleMedium)),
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
      Column(
        key: const ValueKey('grove-how-it-works'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Text('How your grove grows',
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const GuideStep(1, 'Growth', 'Every minute of focus adds one minute of tree growth. Growth pauses during app breaks. '
            'A full tree needs **300 minutes** of growth, including daily social media bonuses.'),
          const GuideStep(2, 'Breaks and exits', 'A two-minute app break costs **1 health**. '
            'Releasing a restricted app costs 5 health; ending the timer early costs 8. '
            'Your earned growth and full trees stay safe.'),
          const GuideStep(3, 'Recovery', 'Every **30 minutes of focus** earns one water and one plant food, and restores 2% health. '
            'Water restores 6% health; plant food restores 10%.'),
          const GuideStep(4, 'Daily usage', 'Under 30 minutes of social media earns **30 growth minutes** tomorrow; 30 minutes to **1 hour** earns 15. '
            'Both earn one water, one plant food and 2% health. Over 2 hours costs 5% health, over 3 hours costs 10% total. '
            'Usage Access is required.'),
          if (state.legacyTrees > 0)
            GuideStep(5, 'Your earlier trees', '${state.legacyTrees} previously earned trees were kept. '
              'Growth minutes start from the new system because earlier durations were not recorded.'),
        ],
      ),
      Text('Your grove stays on this device.', style: theme.textTheme.bodySmall),
    ]);
  }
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
