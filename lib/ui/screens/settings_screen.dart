import 'package:flutter/material.dart';

import '../../controllers/settings_controller.dart';
import '../../controllers/update_controller.dart';
import '../../models/note_models.dart';
import '../../services/offline_pdf_service.dart';
import '../widgets/offline_storage_card.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';
import '../widgets/update_card.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.updates,
    required this.offlineService,
    required this.offlineItems,
    required this.onOfflineChanged,
  });

  final SettingsController settings;
  final UpdateController updates;
  final OfflinePdfService offlineService;
  final List<OfflineNoteMeta> offlineItems;
  final Future<void> Function() onOfflineChanged;

  @override
  Widget build(BuildContext context) {
    return PageBody(
      title: 'Settings',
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
        OfflineStorageCard(
          key: ObjectKey(offlineService),
          service: offlineService,
          revision: offlineItems,
          onChanged: onOfflineChanged,
        ),
        UpdateCard(updates: updates),
      ],
    );
  }
}
