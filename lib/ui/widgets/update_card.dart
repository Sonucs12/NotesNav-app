import 'package:flutter/material.dart';

import '../../controllers/update_controller.dart';
import '../../services/update_service.dart';
import 'section_card.dart';

String _formatMb(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);
String _formatSpeed(double bps) => bps <= 0 ? '--'
    : bps < 1024 * 1024 ? '${(bps / 1024).toStringAsFixed(0)} KB/s'
    : '${(bps / (1024 * 1024)).toStringAsFixed(1)} MB/s';
String _formatEta(int? seconds) {
  if (seconds == null || seconds <= 0) return '';
  if (seconds < 60) return ' · ~${seconds}s left';
  return ' · ~${seconds ~/ 60}m ${seconds % 60}s left';
}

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
        UpdateStatus.preparing => 'Preparing…',
        UpdateStatus.downloading => 'Downloading ($pct%)…',
        UpdateStatus.installing => 'Preparing installation…',
        _ => downloaded ? 'Install update' : 'Update now',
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
          if (downloaded && !downloading)
            const Text('Download complete. Ready to install.'),
          if (updates.message != null) Text(updates.message!),
          if (downloading) ...[
            LinearProgressIndicator(value: dp != null && dp.totalBytes > 0 ? updates.progress : null),
            if (dp != null)
              Text('$pct% · ${_formatMb(dp.receivedBytes)}'
                  '${dp.totalBytes > 0 ? " / ${_formatMb(dp.totalBytes)}" : ""} MB'
                  ' · ${_formatSpeed(dp.bytesPerSecond)}${_formatEta(dp.etaSeconds)}',
                  style: Theme.of(context).textTheme.bodySmall),
          ],
          if (next != null)
            FilledButton.icon(
              onPressed: updates.busy ? null : () => updates.install(
                confirmMobileData: (update) => _confirm(context, update),
              ),
              icon: Icon(downloaded ? Icons.system_update_outlined : Icons.download_outlined),
              label: Text(label),
            )
          else
            OutlinedButton(
              onPressed: updates.busy || appBuild == 0 ? null : () => updates.check(),
              child: Text(updates.status == UpdateStatus.checking
                  ? 'Checking…' : 'Check for updates'),
            ),
        ],
      );
    },
  );
}
