import 'package:flutter/material.dart';

import '../../controllers/update_controller.dart';
import '../../services/update_service.dart';
import 'section_card.dart';

String _formatMb(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);

String _formatSpeed(double bps) {
  if (bps <= 0) return '--';
  if (bps < 1024 * 1024) return '${(bps / 1024).toStringAsFixed(0)} KB/s';
  return '${(bps / (1024 * 1024)).toStringAsFixed(1)} MB/s';
}

String _formatEta(int? seconds) {
  if (seconds == null || seconds <= 0) return '';
  if (seconds < 60) return ' • ~${seconds}s left';
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return ' • ~${m}m ${s}s left';
}

/// Update status and buttons matching DeviceStream's UpdateCard.
class UpdateCard extends StatelessWidget {
  const UpdateCard({
    super.key,
    required this.updates,
    this.onlyWhenAvailable = false,
  });

  final UpdateController updates;
  final bool onlyWhenAvailable;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: updates,
      builder: (context, _) {
        final next = updates.update;
        if (onlyWhenAvailable && next == null) return const SizedBox.shrink();
        final downloading = updates.status == UpdateStatus.downloading;
        final dp = updates.downloadProgress;
        final pct = ((updates.progress) * 100).clamp(0, 100).round();

        return SectionCard(
          icon: Icons.system_update,
          title: next == null ? 'App update' : 'Update available',
          children: [
            Text(
              appBuild == 0
                  ? 'This is a local build.'
                  : next == null
                      ? 'Installed: build $appBuild'
                      : 'Build ${next.build} is ready. You have $appBuild.',
            ),
            if (updates.status == UpdateStatus.current)
              const Text('You have the latest version.'),
            if (updates.message != null) Text(updates.message!),
            if (downloading) ...[
              LinearProgressIndicator(
                value: updates.progress > 0 ? updates.progress : null,
              ),
              if (dp != null)
                Text(
                  '$pct% • ${_formatMb(dp.receivedBytes)}'
                  '${dp.totalBytes > 0 ? " / ${_formatMb(dp.totalBytes)}" : ""} MB'
                  ' • ${_formatSpeed(dp.bytesPerSecond)}${_formatEta(dp.etaSeconds)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
            if (next != null)
              FilledButton.icon(
                onPressed: updates.busy ? null : updates.install,
                icon: const Icon(Icons.download),
                label: Text(downloading ? 'Downloading ($pct%)…' : 'Update now'),
              )
            else
              OutlinedButton(
                onPressed: updates.busy || appBuild == 0
                    ? null
                    : () => updates.check(),
                child: const Text('Check for updates'),
              ),
          ],
        );
      },
    );
  }
}
