import 'package:flutter/material.dart';
import '../../../services/offline_pdf_service.dart';
import '../../../ui/widgets/library_shelf_icon.dart';

typedef HomeDestination = ({IconData icon, String label});

const List<HomeDestination> homeDestinations = [
  (icon: Icons.dashboard_outlined, label: 'Dashboard'),
  (icon: Icons.search, label: 'Search'),
  (icon: Icons.description_outlined, label: 'My Notes'),
  (icon: Icons.emoji_events_outlined, label: 'Quizzes'),
  (icon: Icons.workspace_premium_outlined, label: 'Purchases'),
  (icon: Icons.person_outline, label: 'Profile'),
  (icon: Icons.settings_outlined, label: 'Settings'),
];

class HomeBottomNavigation extends StatelessWidget {
  const HomeBottomNavigation({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Material(
      color: colors.surfaceContainer,
      elevation: 0,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            spacing: 8,
            children: List.generate(homeDestinations.length, (i) {
              final d = homeDestinations[i];
              final selected = i == selectedIndex;
              return InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => onDestinationSelected(i),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 74),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 4,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? colors.secondaryContainer
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Icon(
                            d.icon,
                            size: 22,
                            color: selected
                                ? colors.onSecondaryContainer
                                : colors.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          d.label,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: selected
                                ? colors.onSurface
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}

class HomeLibraryActivityIcon extends StatelessWidget {
  const HomeLibraryActivityIcon({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: OfflinePdfService.downloadActivity,
    child: const LibraryShelfIcon(),
    builder: (_, downloading, icon) => Stack(clipBehavior: Clip.none, children: [
      icon!,
      if (downloading) const Positioned(right: -2, top: -2,
        child: _ActivityDot()),
    ]),
  );
}

class _ActivityDot extends StatefulWidget {
  const _ActivityDot();

  @override
  State<_ActivityDot> createState() => _ActivityDotState();
}

class _ActivityDotState extends State<_ActivityDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController pulse = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 1200),
  )..repeat(reverse: true);

  @override
  void dispose() {
    pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: FadeTransition(
    opacity: Tween<double>(begin: .35, end: 1).animate(pulse),
    child: Container(width: 9, height: 9, decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: const Color(0xff36c977),
      border: Border.all(color: Theme.of(context).colorScheme.surface, width: 1.4),
    )),
  ));
}
