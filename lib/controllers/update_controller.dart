import 'package:flutter/foundation.dart';
import 'package:open_filex/open_filex.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/update_service.dart';

enum UpdateStatus { idle, checking, current, available, downloading, failed }

class UpdateController extends ChangeNotifier {
  UpdateStatus status = UpdateStatus.idle;
  UpdateInfo? update;
  double progress = 0;
  DownloadProgress? downloadProgress;
  String? message;

  bool get busy =>
      status == UpdateStatus.checking || status == UpdateStatus.downloading;

  /// [quiet] is the check at startup, which shows nothing if it fails.
  Future<void> check({bool quiet = false}) async {
    if (busy || appBuild == 0 || githubRepo.isEmpty) return;
    _set(UpdateStatus.checking);
    try {
      update = await findUpdate();
      _set(update == null ? UpdateStatus.current : UpdateStatus.available);
    } catch (_) {
      if (quiet) {
        _set(UpdateStatus.idle);
      } else {
        _set(UpdateStatus.failed, 'Could not check. Connect to the internet.');
      }
    }
  }

  Future<void> install() async {
    final next = update;
    if (next == null || busy) return;
    progress = 0;
    downloadProgress = null;
    _set(UpdateStatus.downloading);
    try {
      final file = await downloadUpdate(next, (dp) {
        downloadProgress = dp;
        progress = dp.progress;
        notifyListeners();
      });
      final result = await OpenFilex.open(file.path);
      if (result.type == ResultType.done) {
        _set(UpdateStatus.available, 'Confirm the installation on screen.');
      } else {
        await launchUrl(next.url, mode: LaunchMode.externalApplication);
        _set(
          UpdateStatus.available,
          'Opened APK download in browser. Allow installing unknown apps if prompted.',
        );
      }
    } catch (e) {
      _set(UpdateStatus.failed, 'Update failed: $e');
    }
  }

  void _set(UpdateStatus next, [String? text]) {
    status = next;
    message = text;
    notifyListeners();
  }
}
