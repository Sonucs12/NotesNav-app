import 'package:flutter/material.dart';

/// Pulsing Material 3 skeleton placeholder matching the app's surface colors.
class SkeletonBox extends StatefulWidget {
  const SkeletonBox({
    super.key,
    this.width = double.infinity,
    required this.height,
    this.radius = 8,
  });

  final double width;
  final double height;
  final double radius;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).colorScheme.surfaceContainerHighest;
    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 0.95).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      ),
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: base,
            borderRadius: BorderRadius.circular(widget.radius),
          ),
        ),
      ),
    );
  }
}

/// Matches `NoteTile` / quiz `ListTile` geometry (44x44 icon + 2 text lines).
class SkeletonListTile extends StatelessWidget {
  const SkeletonListTile({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 8),
      child: Row(
        spacing: 16,
        children: [
          SkeletonBox(width: 44, height: 44, radius: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                SkeletonBox(height: 14, radius: 6),
                SkeletonBox(width: 160, height: 11, radius: 6),
              ],
            ),
          ),
          SkeletonBox(width: 24, height: 24, radius: 12),
        ],
      ),
    );
  }
}

/// Reusable list of skeleton rows for Notes, Quizzes, Purchases, and My Notes.
class SkeletonSectionList extends StatelessWidget {
  const SkeletonSectionList({super.key, this.count = 4});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(count, (_) => const SkeletonListTile()),
    );
  }
}

/// Matches QuickSearch's University / Branch / Semester + Subject form layout.
class SkeletonCourseForm extends StatelessWidget {
  const SkeletonCourseForm({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        SkeletonBox(height: 56, radius: 8),
        SkeletonBox(height: 56, radius: 8),
        Row(
          spacing: 12,
          children: [
            Expanded(child: SkeletonBox(height: 56, radius: 8)),
            Expanded(child: SkeletonBox(height: 56, radius: 8)),
          ],
        ),
      ],
    );
  }
}

/// Matches PremiumLockSheet's payment card + action buttons while fetching.
class SkeletonCardBlock extends StatelessWidget {
  const SkeletonCardBlock({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        SkeletonBox(height: 116, radius: 16),
        SkeletonBox(height: 44, radius: 22),
        Row(
          spacing: 10,
          children: [
            Expanded(child: SkeletonBox(height: 40, radius: 20)),
            Expanded(child: SkeletonBox(height: 40, radius: 20)),
          ],
        ),
      ],
    );
  }
}

/// Reusable Refresh button with inline loading spinner (matches website UI).
class RefreshActionButton extends StatelessWidget {
  const RefreshActionButton({
    super.key,
    required this.loading,
    required this.onPressed,
    this.label = 'Refresh',
  });

  final bool loading;
  final VoidCallback onPressed;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: OutlinedButton.icon(
        onPressed: loading ? null : onPressed,
        icon: loading
            ? const SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.refresh, size: 18),
        label: Text(loading ? 'Fetching...' : label),
      ),
    );
  }
}
