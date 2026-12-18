import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'app_progress.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/cloudinary_service.dart';
import 'cached_qr_image.dart';
import 'messages.dart';

/// The editable QR surface owns its progress; unrelated form fields stay put.
class SupportQrEditor extends StatelessWidget {
  const SupportQrEditor({super.key, required this.controller, required this.busy,
    this.disabled = false});
  final TextEditingController controller;
  final ValueNotifier<bool> busy;
  final bool disabled;

  Future<void> _upload(BuildContext context) async {
    if (disabled || busy.value) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    busy.value = true;
    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery,
        maxWidth: 1200, imageQuality: 90);
      if (picked == null || !context.mounted || FirebaseAuth.instance.currentUser?.uid != uid) return;
      final url = await CloudinaryService.instance.uploadSupportQr(File(picked.path), userId: uid);
      if (!context.mounted || FirebaseAuth.instance.currentUser?.uid != uid) return;
      controller.text = url;
      showMessage(context, 'QR code uploaded.');
    } catch (_) {
      if (context.mounted) showMessage(context, 'QR upload failed. Check internet and try again.');
    } finally {
      if (context.mounted) busy.value = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
      Text('UPI QR code', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0)),
      Center(child: RepaintBoundary(child: ListenableBuilder(
        listenable: Listenable.merge([controller, busy]),
        builder: (context, _) {
          final url = controller.text.trim();
          final uploading = busy.value;
          final enabled = !disabled && !uploading;
          return SizedBox.square(dimension: 120, child: Stack(
            children: [
              Positioned.fill(child: Material(
                color: colors.surfaceContainerHighest,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: colors.outlineVariant)),
                clipBehavior: Clip.antiAlias,
                child: uploading
                  ? const Center(child: AppLoadingIndicator(strokeWidth: 2))
                  : url.isNotEmpty
                    ? Center(child: CachedQrImage(key: ValueKey(url), url: url, size: 110))
                    : InkWell(onTap: enabled ? () => _upload(context) : null,
                        child: Stack(alignment: Alignment.center, children: [
                          Icon(Icons.qr_code_2, size: 96, color: colors.onSurfaceVariant.withValues(alpha: .18)),
                          Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(color: colors.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(8)),
                            child: Column(mainAxisSize: MainAxisSize.min, spacing: 2, children: [
                              Icon(Icons.add, size: 25, color: colors.primary),
                              Text('Upload QR', style: theme.textTheme.labelSmall?.copyWith(color: colors.onSurface)),
                            ])),
                        ])),
              )),
              if (url.isNotEmpty && !uploading)
                Positioned(top: 0, right: 0, child: IconButton(
                  tooltip: 'Remove QR', onPressed: enabled ? controller.clear : null,
                  style: IconButton.styleFrom(backgroundColor: colors.surfaceContainerHighest,
                    foregroundColor: colors.onSurface),
                  icon: const Icon(Icons.close, size: 18),
                )),
            ],
          ));
        },
      ))),
    ]);
  }
}
