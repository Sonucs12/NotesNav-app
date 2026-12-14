import 'package:flutter/material.dart';

import '../../controllers/settings_controller.dart';
import '../../controllers/update_controller.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';
import '../widgets/update_card.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.updates,
  });

  final SettingsController settings;
  final UpdateController updates;

  @override
  Widget build(BuildContext context) {
    return PageBody(
      title: 'Settings',
      subtitle: 'Customize app appearance and check for updates.',
      children: [
        ListenableBuilder(
          listenable: settings,
          builder: (context, _) {
            final current = settings.value.theme;
            return SectionCard(
              icon: Icons.palette_outlined,
              title: 'Theme',
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'system', label: Text('System')),
                    ButtonSegment(value: 'light', label: Text('Light')),
                    ButtonSegment(value: 'dark', label: Text('Dark')),
                  ],
                  selected: {current},
                  showSelectedIcon: false,
                  onSelectionChanged: (sel) => settings.setTheme(sel.first),
                ),
              ],
            );
          },
        ),
        ListenableBuilder(
          listenable: settings,
          builder: (context, _) {
            final theme = Theme.of(context);
            return SectionCard(
              icon: Icons.data_usage_outlined,
              title: 'Data use',
              children: [
                Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        spacing: 4,
                        children: [
                          Text('Mobile data for updates',
                            style: theme.textTheme.bodyLarge?.copyWith(height: 1.3)),
                          Text('Download app updates without asking.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              height: 1.4, color: theme.colorScheme.onSurfaceVariant)),
                        ],
                      ),
                    ),
                    Switch(
                      value: settings.value.mobileDataForUpdates,
                      onChanged: settings.setMobileDataForUpdates,
                    ),
                  ],
                ),
              ],
            );
          },
        ),
        UpdateCard(updates: updates),
      ],
    );
  }
}
