import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/app_share.dart';
import 'app_bottom_sheet.dart';
import 'app_select.dart';
import 'messages.dart';
import 'settings_detail_row.dart';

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
              _ShareTile(icon: Icons.link, title: 'Share download link',
                onTap: () => Navigator.pop(ctx, _ShareChoice.link)),
              if (AppShare.supportsApk)
                _ShareTile(icon: Icons.android, title: 'Share APK file',
                  onTap: () => Navigator.pop(ctx, _ShareChoice.apk)),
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

/// The enclosing card clips only its outer corners, not the middle rows.
class _ShareTile extends StatelessWidget {
  const _ShareTile({required this.icon, required this.title, required this.onTap});
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    shape: const RoundedRectangleBorder(),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
    leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
    title: Text(title, style: settingsDetailTitleStyle(context)),
    trailing: const Icon(Icons.chevron_right),
    onTap: onTap,
  );
}
