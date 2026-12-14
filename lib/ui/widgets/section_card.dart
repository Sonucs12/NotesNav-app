import 'package:flutter/material.dart';

class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.children,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
              spacing: 8,
              children: [
                Icon(icon, color: theme.colorScheme.primary),
                Expanded(
                  child: Text(
                    title,
                    textAlign: TextAlign.start,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
            ),
            for (final child in children)
              if (child is SectionCardRows)
                child
              else
                Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: child),
          ],
        ),
      ),
    );
  }
}

/// Rows use eight pixels of the card's outer space for their rounded hover
/// background and eight pixels inside the row, retaining the 16px text inset.
class SectionCardRows extends StatelessWidget {
  const SectionCardRows({super.key, required this.children, this.dividers = false});

  final List<Widget> children;
  final bool dividers;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < children.length; i++) ...[
        if (dividers && i > 0)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Divider(height: 1, color: Theme.of(context).colorScheme.outlineVariant),
          ),
        children[i],
      ],
    ],
  );
}
