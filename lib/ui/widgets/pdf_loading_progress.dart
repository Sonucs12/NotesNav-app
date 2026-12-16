import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/utils/file_size.dart';
import '../../services/pdf_transfer.dart';

typedef PdfLoadingSnapshot = ({int received, int? total, PdfTransferPhase phase});

/// Isolate download progress from the reader, app bar and PDF rendering.
class PdfLoadingProgress extends StatelessWidget {
  const PdfLoadingProgress({super.key, required this.progress});
  final ValueListenable<PdfLoadingSnapshot> progress;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Center(child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: ValueListenableBuilder<PdfLoadingSnapshot>(
        valueListenable: progress,
        builder: (context, state, _) {
          final theme = Theme.of(context);
          final colors = theme.colorScheme;
          final waiting = state.phase == PdfTransferPhase.waiting;
          final retrying = state.phase == PdfTransferPhase.retrying;
          final total = state.total ?? 0;
          final received = state.received;
          final label = waiting ? 'Waiting for internet…' : 'Loading PDF…';
          final fraction = total > 0 ? (received / total).clamp(0.0, 1.0).toDouble() : null;
          String size(int bytes) => formatFileSize(bytes, kbDecimals: 0, showBytes: false);
          return Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              if (fraction != null || received > 0)
                SizedBox(width: 240, child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: fraction ?? (waiting || retrying ? 0.0 : null),
                    minHeight: 6,
                  ),
                ))
              else if (waiting)
                Icon(Icons.wifi_off_outlined, size: 32, color: colors.primary)
              else
                const CircularProgressIndicator(),
              Text(
                fraction != null
                  ? '$label ${(fraction * 100).toStringAsFixed(0)}% (${size(received)} / ${size(total)})'
                  : received > 0 ? '$label ${size(received)}' : label,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
              ),
            ],
          );
        },
      ),
    )),
  );
}
