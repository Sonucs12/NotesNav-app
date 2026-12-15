import 'package:flutter/material.dart';

import '../../controllers/update_controller.dart';
import '../../services/update_service.dart';
import 'section_card.dart';
import 'messages.dart';

String _formatMb(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);
class UpdateCard extends StatelessWidget {
  const UpdateCard({super.key, required this.updates});
  final UpdateController updates;

  Future<UpdateDataConsent> _confirm(BuildContext context, UpdateInfo update) async {
    if (!context.mounted) return UpdateDataConsent.cancel;
    var always = false;
    return await showDialog<UpdateDataConsent>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          scrollable: true,
          title: const Row(
            spacing: 10,
            children: [
              Icon(Icons.data_usage_outlined),
              Expanded(child: Text('Download using mobile data?')),
            ],
          ),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              Text(update.size > 0
                  ? 'This update is ${_formatMb(update.size)} MB and may use your data plan.'
                  : 'This update may use your data plan.'),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Always allow app updates using mobile data'),
                value: always,
                onChanged: (value) => setState(() => always = value ?? false),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, UpdateDataConsent.cancel),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context,
                  always ? UpdateDataConsent.always : UpdateDataConsent.once),
              child: const Text('Download now'),
            ),
          ],
        ),
      ),
    ) ?? UpdateDataConsent.cancel;
  }

  Future<void> _run(BuildContext context, Future<void> Function() action) async {
    await action();
    final notice = updates.takeNotice();
    if (notice != null && context.mounted) showMessage(context, notice, error: true);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: updates,
    builder: (context, _) {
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
          Text(appBuild == 0 ? 'This is a local build.'
              : next == null ? 'Installed: build $appBuild'
              : 'Build ${next.build} is ready'
                '${next.size > 0 ? ' (${_formatMb(next.size)} MB)' : ''}. You have $appBuild.'),
          if (updates.status == UpdateStatus.current)
            const Text('You have the latest version.'),
          if (updates.message != null)
            Text(updates.message!)
          else if (downloaded && !downloading)
            const Text('Download complete. Ready to install.'),
          if (downloading) ...[
            Text(dp?.waitingForNetwork == true
                ? 'Waiting for an allowed network…'
                : 'Downloading in background. You can leave this screen.'),
            LinearProgressIndicator(value: dp != null && dp.totalBytes > 0 ? updates.progress : null),
            if (dp != null)
              Text(
                '${_formatMb(dp.receivedBytes)} MB'
                '${dp.totalBytes > 0 ? " of ${_formatMb(dp.totalBytes)} MB · $pct%" : ""}',
              ),
          ],
          if (next != null)
            FilledButton.icon(
              onPressed: updates.busy ? null : () => _run(context, () => updates.install(
                confirmMobileData: (update) => _confirm(context, update),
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
