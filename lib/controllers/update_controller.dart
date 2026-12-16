import 'dart:io';

import 'package:flutter/foundation.dart';

import '../services/app_errors.dart';
import '../services/update_bridge.dart';
import '../services/network_monitor.dart';
import '../services/update_service.dart';
import 'settings_controller.dart';

enum UpdateStatus {
  idle, checking, current, available, preparing, downloading, installing,
  permissionRequired, readyToInstall, failed,
}

typedef UpdateResumer = Future<File?> Function(
  UpdateInfo update, void Function(DownloadProgress) onProgress,
);

typedef UpdateDownloader = Future<File> Function(
  UpdateInfo update, void Function(DownloadProgress) onProgress,
);

class UpdateController extends ChangeNotifier {
  UpdateController(
    this._settings, {
    Future<bool?> Function()? onlineCheck,
    Future<UpdateInfo?> Function()? updateLookup,
    bool? updatesEnabled,
    UpdateDownloader? downloader,
    Future<File?> Function(UpdateInfo)? cacheLookup,
    UpdateResumer? resumer,
    Future<bool> Function(String)? apkInstaller,
  }) : _onlineCheck = onlineCheck ?? NetworkMonitor.instance.refresh,
       _download = downloader ?? downloadUpdate,
       _lookup = updateLookup ?? findUpdate,
       _enabled = updatesEnabled ?? (appBuild != 0 && githubRepo.isNotEmpty),
       _cacheLookup = cacheLookup ?? cachedUpdate,
       _resume = resumer ?? resumeUpdate,
       _installApk = apkInstaller ?? UpdateBridge.installApk;

  final SettingsController _settings;
  final Future<bool?> Function() _onlineCheck;
  final UpdateDownloader _download;
  final Future<UpdateInfo?> Function() _lookup;
  final bool _enabled;
  String? _notice;
  String? takeNotice() {
    final notice = _notice;
    _notice = null;
    return notice;
  }
  final Future<File?> Function(UpdateInfo) _cacheLookup;
  final UpdateResumer _resume;
  final Future<bool> Function(String) _installApk;
  File? _downloadedFile;
  UpdateInfo? _downloadedUpdate;
  bool _disposed = false;

  UpdateStatus status = UpdateStatus.idle;
  UpdateInfo? update;
  double progress = 0;
  DownloadProgress? downloadProgress;
  String? message;

  bool get hasDownloadedUpdate =>
      _downloadedFile != null && identical(_downloadedUpdate, update);

  bool get busy => status == UpdateStatus.checking ||
      status == UpdateStatus.preparing ||
      status == UpdateStatus.downloading ||
      status == UpdateStatus.installing;

  bool _sameRelease(UpdateInfo? a, UpdateInfo? b) =>
      a != null && b != null && a.build == b.build && a.url == b.url &&
      a.size == b.size && a.digest == b.digest;

  /// Both startup/manual checks and Update now use the same fresh lookup.
  Future<void> _refresh() async {
    final next = await _lookup();
    if (_disposed) return;
    if (!_sameRelease(_downloadedUpdate, next)) {
      _downloadedUpdate = null;
      _downloadedFile = null;
      progress = 0;
      downloadProgress = null;
    } else {
      _downloadedUpdate = next;
    }
    update = next;
  }

  Future<bool> _checkLatest({required bool quiet}) async {
    _notice = null;
    _set(UpdateStatus.checking);
    try {
      if (await _onlineCheck() == false) {
        if (!quiet) _notice = 'No internet connection.';
        _set(quiet ? (update == null ? UpdateStatus.idle : UpdateStatus.available) : UpdateStatus.failed);
        return false;
      }
      if (_disposed) return false;
      await _refresh();
      return !_disposed;
    } catch (e) {
      if (!quiet) {
        _notice = friendlyError(e, fallback: 'Could not check for updates. Try again.');
      }
      _set(quiet ? (update == null ? UpdateStatus.idle : UpdateStatus.available)
          : UpdateStatus.failed);
      return false;
    }
  }

  Future<void> check({bool quiet = false}) async {
    if (busy || !_enabled || _disposed) return;
    if (!await _checkLatest(quiet: quiet)) return;
    try {
      final next = update;
      if (next == null) {
        _set(UpdateStatus.current);
        return;
      }
      if (!hasDownloadedUpdate) {
        await _recover(next);
      }
      if (_disposed) return;
      if (quiet && _settings.value.autoDownloadUpdates && !hasDownloadedUpdate) {
        await _prepare(next, downloadOnly: true, automatic: true, recovered: true);
      } else {
        _set(hasDownloadedUpdate ? UpdateStatus.readyToInstall : UpdateStatus.available);
      }
    } catch (e) {
      if (!quiet) {
        _notice = friendlyError(e, fallback: 'Could not check for updates. Try again.');
      }
      _set(quiet ? (update == null ? UpdateStatus.idle : UpdateStatus.available)
          : UpdateStatus.failed);
    }
  }

  // Keep one progress stream and skip identical native status reports.
  void _reportProgress(DownloadProgress dp) {
    if (_disposed) return;
    final old = downloadProgress;
    if (status == UpdateStatus.downloading && old != null &&
        old.receivedBytes == dp.receivedBytes && old.totalBytes == dp.totalBytes &&
        old.progress == dp.progress && old.waitingForNetwork == dp.waitingForNetwork) return;
    downloadProgress = dp;
    progress = dp.progress;
    _set(UpdateStatus.downloading);
  }

  Future<File?> _recover(UpdateInfo next) async {
    File? file;
    if (hasDownloadedUpdate && next.digest == null) {
      final saved = _downloadedFile!;
      if (await saved.exists() && (next.size <= 0 || await saved.length() == next.size)) {
        file = saved;
      }
    }
    file ??= await _cacheLookup(next);
    if (_disposed) return null;
    file ??= await _resume(next, _reportProgress);
    if (_disposed) return null;
    if (file != null) {
      _downloadedFile = file;
      _downloadedUpdate = next;
      progress = 1;
    }
    return file;
  }

  Future<void> install({bool downloadOnly = false}) async {
    if (busy || _disposed || !_enabled) return;
    if (!await _checkLatest(quiet: false)) return;
    final next = update;
    if (next == null) {
      _set(UpdateStatus.current);
      return;
    }
    await _prepare(next, downloadOnly: downloadOnly);
  }

  Future<void> _prepare(UpdateInfo next, {required bool downloadOnly,
    bool automatic = false, bool recovered = false}) async {
    _set(UpdateStatus.preparing);
    try {
      File? file = recovered ? null : await _recover(next);
      if (_disposed) return;
      if (file == null) {
        _downloadedFile = null;
        _downloadedUpdate = null;
        if (automatic && !_settings.value.autoDownloadUpdates) {
          _set(UpdateStatus.available);
          return;
        }
        if (await _onlineCheck() == false) {
          if (!automatic) _notice = 'No internet connection.';
          _set(automatic ? UpdateStatus.available : UpdateStatus.failed);
          return;
        }
        if (_disposed) return;
        if (automatic && !_settings.value.autoDownloadUpdates) {
          _set(UpdateStatus.available);
          return;
        }
        progress = 0;
        downloadProgress = null;
        _set(UpdateStatus.downloading);
        file = await _download(next, _reportProgress);
      }
      if (_disposed) return;
      _downloadedFile = file;
      _downloadedUpdate = next;
      progress = 1;
      if (downloadOnly) {
        _set(UpdateStatus.readyToInstall, 'Download complete. Tap Install update when ready.');
        return;
      }
      _set(UpdateStatus.installing);
      final started = await _installApk(file.path);
      _set(started ? UpdateStatus.readyToInstall : UpdateStatus.permissionRequired,
        started ? 'Confirm the installation on screen.'
            : 'Enable Allow from this source, return here, then tap Install update.');
    } catch (e) {
      if (!automatic) {
        _notice = friendlyError(e, fallback: status == UpdateStatus.installing
            ? 'Could not open the installer. Try again.'
            : 'Could not download the update. Try again.');
      }
      _set(automatic ? UpdateStatus.available : UpdateStatus.failed);
    }
  }

  void _set(UpdateStatus next, [String? text]) {
    if (_disposed) return;
    status = next;
    message = text;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
