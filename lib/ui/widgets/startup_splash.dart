import 'package:flutter/material.dart';

import 'notesnav_logo.dart';

class StartupSplash extends StatelessWidget {
  const StartupSplash({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final reduce = MediaQuery.disableAnimationsOf(context);
    return ColoredBox(
      color: dark ? const Color(0xFF101715) : const Color(0xFFF8FBFA),
      child: Stack(fit: StackFit.expand, children: [
        Center(child: TweenAnimationBuilder<double>(
          duration: Duration(milliseconds: reduce ? 0 : 240),
          tween: Tween(begin: reduce ? 1.0 : .96, end: 1.0),
          curve: Curves.easeOutCubic,
          builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
          child: const RepaintBoundary(child: NotesNavLogo(size: 128)),
        )),
        SafeArea(child: LayoutBuilder(builder: (_, size) {
          if (size.maxHeight < 260) return const SizedBox.shrink();
          return Align(alignment: Alignment.bottomCenter, child: Padding(
            padding: EdgeInsets.only(bottom: size.maxHeight * .065),
            child: FittedBox(fit: BoxFit.scaleDown, child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('NotesNav', style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700, color: theme.colorScheme.onSurface)),
                const SizedBox(height: 4),
                Text('Learn • Practice • Grow', style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant)),
              ],
            )),
          ));
        })),
      ]),
    );
  }
}

class StartupReveal extends StatelessWidget {
  const StartupReveal({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0.0, end: 1.0),
    duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 160),
    curve: Curves.easeOut,
    child: child,
    builder: (context, opacity, page) => ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Opacity(opacity: opacity, child: page),
    ),
  );
}
