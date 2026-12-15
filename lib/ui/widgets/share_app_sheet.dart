import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/app_share.dart';
import 'app_bottom_sheet.dart';
import 'app_select.dart';
import 'messages.dart';

enum _ShareChoice { link, apk }

bool _sharing = false;

/// Shared by Settings and About. Close the sheet before opening Android's chooser.
Future<void> showShareAppSheet(BuildContext context) async {
  if (_sharing) return;
  _sharing = true;
  try {
    final choice = await showAppBottomSheet<_ShareChoice>(
      context: context,
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            const SheetHeading(title: 'Share NotesNav'),
            AppSelectGroup(children: [
              ListTile(
                leading: const Icon(Icons.link),
                title: const Text('Share download link'),
                subtitle: const Text('Share the latest version online.'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(ctx, _ShareChoice.link),
              ),
              if (AppShare.supportsApk)
                ListTile(
                  leading: const Icon(Icons.android),
                  title: const Text('Share APK file'),
                  subtitle: const Text('Share your installed app without internet.'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pop(ctx, _ShareChoice.apk),
                ),
            ]),
          ],
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    if (choice == _ShareChoice.apk) {
      showMessage(context, 'Preparing APK to share…');
      await AppShare.shareApk();
    } else {
      await AppShare.shareLink();
      if (context.mounted && !AppShare.supportsApk) {
        showMessage(context, 'Download link copied.');
      }
    }
  } on PlatformException catch (e) {
    if (context.mounted) {
      showMessage(context, e.code == 'split_apk'
          ? 'This installation cannot be shared as one APK. Share the download link instead.'
          : 'Could not share NotesNav. Try sharing the download link.',
        error: true);
    }
  } catch (_) {
    if (context.mounted) showMessage(context, 'Could not share NotesNav. Try again.', error: true);
  } finally {
    _sharing = false;
  }
}
