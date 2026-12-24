import 'package:flutter/material.dart';
import '../../core/platform/platform_capabilities.dart';

import '../../features/notices/beu_notices.dart';
import '../../controllers/settings_controller.dart';
import '../../controllers/update_controller.dart';
import '../../models/note_models.dart';
import '../../services/offline_pdf_service.dart';
import '../widgets/offline_storage_card.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';
import '../widgets/settings_detail_row.dart';
import '../widgets/share_app_sheet.dart';
import '../widgets/ui_spacing.dart';
import '../widgets/update_card.dart';
import 'about_screen.dart';
import 'guide_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.updates,
    required this.offlineService,
    required this.offlineItems,
    required this.onOfflineChanged,
    required this.onExplore,
  });

  final SettingsController settings;
  final UpdateController updates;
  final OfflinePdfService offlineService;
  final List<OfflineNoteMeta> offlineItems;
  final Future<void> Function() onOfflineChanged;
  final VoidCallback onExplore;

  Future<void> _openAbout(BuildContext context) async {
    final explore = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const AboutScreen()),
    );
    if (explore == true && context.mounted) onExplore();
  }

  @override
  Widget build(BuildContext context) {
    return PageBody(
      title: 'Settings',
      children: [
        ListenableBuilder(
          listenable: settings.theme,
          builder: (context, _) {
            final current = settings.theme.value;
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
        if (BeuInbox.instance.android) const BeuNotificationSettings(),
        OfflineStorageCard(
          key: ObjectKey(offlineService),
          service: offlineService,
          revision: offlineItems,
          onChanged: onOfflineChanged,
        ),
        SectionCard(
          icon: Icons.info_outline,
          title: 'About',
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => openNotesNavGuide(context),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: UiSpacing.rowInner, vertical: 8),
                child: SettingsDetailRow(
                  title: 'Guide',
                  subtitle: 'Notes, Library Space, Web search, notices and Focus Mode.',
                  trailing: Icon(Icons.chevron_right),
                ),
              ),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => _openAbout(context),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: UiSpacing.rowInner, vertical: 8),
                child: SettingsDetailRow(
                  title: 'About NotesNav',
                  subtitle: 'Learn about the app and its purpose.',
                  trailing: Icon(Icons.chevron_right),
                ),
              ),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => showShareAppSheet(context),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: UiSpacing.rowInner, vertical: 8),
                child: SettingsDetailRow(
                  title: 'Share NotesNav',
                  subtitle: 'Share the app with your classmates.',
                  trailing: Icon(Icons.share_outlined),
                ),
              ),
            ),
          ],
        ),
        if (PlatformCapabilities.current.apkUpdates) ...[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SettingsDetailRow(
              title: 'Auto download updates',
              subtitle: 'Download on launch using Wi-Fi or mobile data.',
              trailing: SettingsSwitch(
                valueListenable: settings.autoDownloadUpdates,
                onChanged: settings.setAutoDownloadUpdates,
              ),
            ),
          ),
        ),
        UpdateCard(updates: updates),
        ] else const SectionCard(icon: Icons.system_update_outlined, title: 'App updates',
          children: [Text(PlatformCapabilities.updatesUnavailable)]),
      ],
    );
  }
}
