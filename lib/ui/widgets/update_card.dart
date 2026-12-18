import 'package:flutter/material.dart';
import 'app_progress.dart';

import '../../core/utils/file_size.dart';

import '../../controllers/update_controller.dart';
import '../../controllers/settings_controller.dart';
import '../../services/update_service.dart';
import 'section_card.dart';
import 'messages.dart';
import 'settings_detail_row.dart';

class UpdateCard extends StatelessWidget {
  const UpdateCard({super.key, required this.updates, required this.settings});
  final UpdateController updates;
  final SettingsController settings;

  Future<void> _run(BuildContext context, Future<void> Function() action) async {
    await action();
    final notice = updates.takeNotice();
    if (notice != null && context.mounted) showMessage(context, notice, error: true);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: updates,
    child: ListenableBuilder(
      listenable: settings,
      builder: (context, _) => SettingsDetailRow(
        title: 'Auto download updates',
        subtitle: 'Download on launch using Wi-Fi or mobile data.',
        trailing: Switch(
          value: settings.value.autoDownloadUpdates,
          onChanged: settings.setAutoDownloadUpdates,
        ),
      ),
    ),
    builder: (context, autoDownload) {
      final next = updates.update;
      final downloading = updates.status == UpdateStatus.downloading;
      final downloaded = updates.hasDownloadedUpdate;
      final dp = updates.downloadProgress;
      final pct = (updates.progress * 100).clamp(0, 100).round();
      final label = switch (updates.status) {
        UpdateStatus.checking => 'Checking…',
        UpdateStatus.preparing => 'Preparing…',
        UpdateStatus.downloading => 'Downloading…',
        UpdateStatus.installing => 'Opening installer…',
        _ => downloaded ? 'Install update' : 'Download update',
      };
      return SectionCard(
        icon: Icons.system_update_outlined,
        title: next == null ? 'App update' : 'Update available',
        children: [
          autoDownload!,
          Text(appBuild == 0 ? 'This is a local build.'
              : next == null ? 'Installed: build $appBuild'
              : 'Build ${next.build} is ready'
                '${next.size > 0 ? ' (${formatMegabytes(next.size)} MB)' : ''}. You have $appBuild.'),
          if (updates.status == UpdateStatus.current)
            const Text('You have the latest version.'),
          if (updates.message != null)
            Text(updates.message!)
          else if (downloaded && !downloading)
            const Text('Download complete. Ready to install.'),
          if (downloading) ...[
            Text(dp?.waitingForNetwork == true
                ? 'Waiting for internet…'
                : 'Downloading in background. You can leave this screen.'),
            AppLinearProgress(value: dp != null && dp.totalBytes > 0 ? updates.progress : null),
            if (dp != null)
              Text(
                '${formatMegabytes(dp.receivedBytes)} MB'
                '${dp.totalBytes > 0 ? " of ${formatMegabytes(dp.totalBytes)} MB · $pct%" : ""}',
              ),
          ],
          if (next != null)
            FilledButton.icon(
              onPressed: updates.busy ? null : () => _run(context, () => updates.install(
                downloadOnly: !downloaded,
              )),
              icon: Icon(downloaded ? Icons.system_update_outlined : Icons.download_outlined),
              label: Text(label),
            )
          else
            OutlinedButton(
              onPressed: updates.busy || appBuild == 0 ? null : () => _run(context, () => updates.check()),
              child: Text(updates.status == UpdateStatus.checking
                  ? 'Checking…' : 'Check for updates'),
            ),
        ],
      );
    },
  );
}
