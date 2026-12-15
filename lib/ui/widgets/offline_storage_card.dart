import 'package:flutter/material.dart';

import '../../services/offline_pdf_service.dart';
import 'confirm_dialog.dart';
import 'messages.dart';
import 'section_card.dart';

class OfflineStorageCard extends StatefulWidget {
  const OfflineStorageCard({super.key, required this.service, required this.revision,
    required this.onChanged});
  final OfflinePdfService service;
  final Object revision;
  final Future<void> Function() onChanged;

  @override
  State<OfflineStorageCard> createState() => _OfflineStorageCardState();
}

class _OfflineStorageCardState extends State<OfflineStorageCard> {
  late Future<({int count, int bytes})> _usage;
  bool _clearing = false;

  @override
  void initState() {
    super.initState();
    _usage = widget.service.storageUsage();
  }

  @override
  void didUpdateWidget(covariant OfflineStorageCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.service, widget.service) ||
        !identical(oldWidget.revision, widget.revision)) {
      _usage = widget.service.storageUsage();
    }
  }

  String _format(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  Future<void> _clear() async {
    if (_clearing) return;
    final service = widget.service;
    setState(() => _clearing = true);
    try {
      final confirmed = await showConfirmDialog(
        context: context,
        title: 'Delete all offline PDFs?',
        message: 'All downloaded PDFs for this account will be removed from this device. Your purchases and other account data will not be deleted. You can download them again.',
        confirmLabel: 'Delete all',
      );
      if (!confirmed || !mounted || !identical(service, widget.service) || !service.active.value) return;
      await service.clearOfflineNotes();
      if (!mounted || !identical(service, widget.service)) return;
      showMessage(context, 'Offline downloads deleted.');
    } catch (e) {
      if (mounted) showError(context, e, fallback: 'Could not clear offline storage.');
    } finally {
      if (mounted && identical(service, widget.service)) {
        setState(() {
          _clearing = false;
          _usage = service.storageUsage();
        });
        await widget.onChanged();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SectionCard(
      icon: Icons.storage_outlined,
      title: 'Storage',
      children: [
        FutureBuilder<({int count, int bytes})>(
          future: _usage,
          builder: (context, snapshot) {
            final usage = snapshot.data;
            return Row(
              spacing: 8,
              children: [
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text('Offline Library', style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurface, fontWeight: FontWeight.w500)),
                    Text(snapshot.hasError ? 'Storage unavailable'
                      : usage == null ? 'Calculating storage…'
                      : '${usage.count} PDFs · ${_format(usage.bytes)}',
                      style: theme.textTheme.bodyMedium),
                  ],
                )),
                ValueListenableBuilder<Map<String, double?>>(
                  valueListenable: OfflinePdfService.downloadProgress,
                  builder: (context, downloads, _) => IconButton(
                    tooltip: 'Delete all offline PDFs',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: _clearing || downloads.isNotEmpty || (usage?.count ?? 0) == 0
                        ? null : _clear,
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}
