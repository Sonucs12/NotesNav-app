import 'app_icons.dart';
import 'package:flutter/material.dart';

import '../../core/utils/file_size.dart';
import '../../controllers/update_controller.dart';
import '../../services/update_service.dart';
import 'app_progress.dart';
import 'messages.dart';
import 'settings_detail_row.dart';
import 'ui_spacing.dart';

class UpdateCard extends StatelessWidget {
  const UpdateCard({super.key, required this.updates});
  final UpdateController updates;

  Future<void> _run(BuildContext context, Future<void> Function() action) async {
    await action();
    final notice = updates.takeNotice();
    if (notice != null && context.mounted) showMessage(context, notice, error: true);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: updates,
    builder: (context, _) {
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      final next = updates.update;
      final downloading = updates.status == UpdateStatus.downloading;
      final downloaded = updates.hasDownloadedUpdate;
      final dp = updates.downloadProgress;
      final pct = (updates.progress * 100).clamp(0, 100).round();
      final current = updates.status == UpdateStatus.current && next == null;
      final failed = updates.status == UpdateStatus.failed;
      final status = switch (updates.status) {
        UpdateStatus.checking => 'Checking for updates…',
        UpdateStatus.preparing => 'Preparing update…',
        UpdateStatus.downloading => dp?.waitingForNetwork == true
            ? 'Waiting for internet…' : 'Downloading update…',
        UpdateStatus.installing => 'Opening installer…',
        UpdateStatus.permissionRequired => 'Installation permission required',
        UpdateStatus.readyToInstall => 'Update ready to install',
        UpdateStatus.failed => next == null ? 'Could not check for updates' : 'Update failed',
        _ => current ? 'App is latest version'
            : next != null ? 'App update available' : 'App update',
      };
      final accent = current ? const Color(0xFF2E9D62)
          : failed ? colors.error
          : next != null ? const Color(0xFFE8B54B) : colors.primary;
      final foreground = current ? Colors.white
          : failed ? colors.onError
          : next != null ? const Color(0xFF332300) : colors.onPrimary;
      final label = switch (updates.status) {
        UpdateStatus.checking => 'Checking…',
        UpdateStatus.preparing => 'Preparing…',
        UpdateStatus.downloading => 'Downloading…',
        UpdateStatus.installing => 'Opening installer…',
        _ => downloaded ? 'Install update' : 'Download update',
      };
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: UiSpacing.cardGap,
            children: [
              Row(spacing: 12, children: [
                CircleAvatar(
                  radius: 21,
                  backgroundColor: accent,
                  foregroundColor: foreground,
                  child: Icon(current ? Icons.check_rounded
                      : failed ? Icons.error_outline
                      : next != null ? Icons.system_update_rounded : Icons.system_update_outlined,
                    size: 23),
                ),
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 3,
                  children: [
                    Text(status, style: settingsDetailTitleStyle(context)),
                    Text(next != null
                      ? 'Build ${next.build} available · ${appBuild > 0 ? "Build $appBuild installed" : "Local build"}'
                      : appBuild > 0 ? 'Build $appBuild' : 'Local build',
                      style: theme.textTheme.bodySmall),
                  ],
                )),
              ]),
              if (updates.status == UpdateStatus.permissionRequired)
                const Text('Allow installation from this source.'),
              if (downloading) ...[
                AppLinearProgress(value: dp != null && dp.totalBytes > 0 ? updates.progress : null),
                if (dp != null)
                  Text(
                    '${formatMegabytes(dp.receivedBytes)} MB'
                    '${dp.totalBytes > 0 ? " / ${formatMegabytes(dp.totalBytes)} MB · $pct%" : ""}',
                    style: theme.textTheme.bodySmall,
                  ),
              ],
              if (next != null)
                FilledButton.icon(
                  onPressed: updates.busy ? null : () => _run(context, () => updates.install(
                    downloadOnly: !downloaded,
                  )),
                  icon: Icon(downloaded ? Icons.system_update_outlined : AppIcons.download),
                  label: Text(label),
                )
              else
                OutlinedButton(
                  onPressed: updates.busy || appBuild == 0 ? null : () => _run(context, () => updates.check()),
                  child: Text(updates.status == UpdateStatus.checking ? 'Checking…' : 'Check for updates'),
                ),
            ],
          ),
        ),
      );
    },
  );
}
