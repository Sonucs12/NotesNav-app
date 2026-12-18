import 'package:flutter/material.dart';

/// One shared pulse per skeleton group instead of one ticker per rectangle.
class _SkeletonPulse extends StatefulWidget {
  const _SkeletonPulse({required this.child});
  final Widget child;
  @override
  State<_SkeletonPulse> createState() => _SkeletonPulseState();
}

class _SkeletonPulseState extends State<_SkeletonPulse> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this,
    duration: const Duration(milliseconds: 1100));
  late final _opacity = Tween<double>(begin: .45, end: .95)
    .chain(CurveTween(curve: Curves.easeInOut)).animate(_controller);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final visible = TickerMode.of(context);
    if (reducedMotion || !visible) {
      _controller.stop();
      if (reducedMotion) _controller.value = 1;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }
  @override
  void dispose() { _controller.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: FadeTransition(
    opacity: _opacity,
    // Cache static shapes separately so opacity ticks do not repaint them.
    child: RepaintBoundary(child: _SkeletonScope(child: widget.child)),
  ));
}

class _SkeletonScope extends InheritedWidget {
  const _SkeletonScope({required super.child});
  @override
  bool updateShouldNotify(_SkeletonScope oldWidget) => false;
}

/// Pulsing Material 3 skeleton placeholder matching the app's surface colors.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.width = double.infinity,
    required this.height, this.radius = 8});
  final double width, height, radius;

  @override
  Widget build(BuildContext context) {
    final box = SizedBox(width: width, height: height, child: DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(radius),
      ),
    ));
    return context.dependOnInheritedWidgetOfExactType<_SkeletonScope>() == null
      ? _SkeletonPulse(child: box) : box;
  }
}

/// Matches `NoteTile` / quiz `ListTile` geometry (44x44 icon + 2 text lines).
class SkeletonListTile extends StatelessWidget {
  const SkeletonListTile({super.key});

  @override
  Widget build(BuildContext context) {
    const row = Padding(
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
    // A standalone row also shares one pulse rather than four tickers.
    return context.dependOnInheritedWidgetOfExactType<_SkeletonScope>() == null
        ? const _SkeletonPulse(child: row) : row;
  }
}

/// Reusable list of skeleton rows for Notes, Quizzes, Purchases, and My Notes.
class SkeletonSectionList extends StatelessWidget {
  const SkeletonSectionList({super.key, this.count = 4});

  final int count;

  @override
  Widget build(BuildContext context) {
    return _SkeletonPulse(child: Column(
      children: List.generate(count, (_) => const SkeletonListTile()),
    ));
  }
}

/// Matches QuickSearch's University / Branch / Semester + Subject form layout.
class SkeletonCourseForm extends StatelessWidget {
  const SkeletonCourseForm({super.key});

  @override
  Widget build(BuildContext context) {
    return const _SkeletonPulse(child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        SkeletonBox(height: 52, radius: 12),
        SkeletonBox(height: 52, radius: 12),
        SkeletonBox(height: 52, radius: 12),
        SkeletonBox(height: 52, radius: 12),
      ],
    ));
  }
}

/// Matches PremiumLockSheet's payment card + action buttons while fetching.
class SkeletonCardBlock extends StatelessWidget {
  const SkeletonCardBlock({super.key});

  @override
  Widget build(BuildContext context) {
    return const _SkeletonPulse(child: Column(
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
    ));
  }
}
