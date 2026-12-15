import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app_errors.dart';
import 'update_bridge.dart';

const appBuild = int.fromEnvironment('BUILD');
const githubRepo = String.fromEnvironment(
  'GITHUB_REPO',
  defaultValue: 'Sonucs12/NotesNav-app',
);
// Keep the local filename unchanged for the native installer and cache.
const _assetName = 'NotesNav.apk';

/// Prefer the running app's ABI (not merely the phone's advertised CPU).
/// Only the universal APK is a fallback; never select a different ABI.
List<String> updateAssetNames(Abi abi) => [
  if (abi == Abi.androidArm64) 'NotesNav-arm64.apk',
  if (abi == Abi.androidArm) 'NotesNav-armv7.apk',
  if (abi == Abi.androidX64) 'NotesNav-x64.apk',
  _assetName,
];

UpdateInfo? selectUpdateAsset(
  int build, List<dynamic> assets, Abi abi,
) {
  for (final name in updateAssetNames(abi)) {
    for (final item in assets) {
      if (item is! Map<String, dynamic> || item['name'] != name) continue;
      final raw = item['browser_download_url'];
      final url = raw is String ? Uri.tryParse(raw) : null;
      if (url == null || url.scheme != 'https' || url.host != 'github.com') continue;
      return UpdateInfo(build, url, item['size'] as int? ?? 0,
          item['digest'] as String?);
    }
  }
  return null;
}

class UpdateInfo {
  const UpdateInfo(this.build, this.url, this.size, this.digest);

  final int build;
  final Uri url;
  final int size;
  final String? digest;
}

class DownloadProgress {
  const DownloadProgress({
    required this.receivedBytes,
    required this.totalBytes,
    required this.progress,
    this.waitingForNetwork = false,
  });

  final int receivedBytes;
  final int totalBytes;
  final double progress;
  final bool waitingForNetwork;
}

Future<UpdateInfo?> findUpdate() async {
  if (githubRepo.isEmpty) return null;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client.getUrl(
      Uri.parse('https://api.github.com/repos/$githubRepo/releases/latest'),
    );
    request.headers.set(HttpHeaders.userAgentHeader, 'NotesNav');
    request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
    request.headers.set('Pragma', 'no-cache');
    final response = await request.close().timeout(const Duration(seconds: 20));
    final body = await response.transform(utf8.decoder).join()
        .timeout(const Duration(seconds: 20));
    if (response.statusCode == HttpStatus.notFound) return null;
    if (response.statusCode != HttpStatus.ok) {
      throw const AppFailure('Could not check for updates. Try again shortly.');
    }
    final release = jsonDecode(body) as Map<String, dynamic>;
    final tag = release['tag_name'] as String? ?? '';
    final build = int.tryParse(tag.replaceFirst('build-', '')) ?? 0;
    if (build <= appBuild) return null;
    final selected = selectUpdateAsset(
      build, release['assets'] as List<dynamic>? ?? const [], Abi.current(),
    );
    if (selected == null) {
      throw const AppFailure('The latest update is not ready for your device. Try again later.');
    }
    return selected;
  } finally {
    client.close(force: true);
  }
}

Future<File> _updateFile() async {
  final directory = await getExternalStorageDirectory();
  if (directory == null) throw const FileSystemException('Update storage unavailable.');
  return File(p.join(directory.path, 'updates', _assetName));
}

Future<bool> _matches(File file, UpdateInfo update) async {
  if (!await file.exists()) return false;
  final length = await file.length();
  if (length == 0 || (update.size > 0 && length != update.size)) return false;
  final digest = update.digest;
  return digest == null || digest == 'sha256:${await sha256.bind(file.openRead()).first}';
}

/// Only reuse a previous session's APK when the published SHA-256 matches.
Future<File?> cachedUpdate(UpdateInfo update) async {
  if (update.digest == null || !Platform.isAndroid) return null;
  try {
    final file = await _updateFile();
    return await _matches(file, update) ? file : null;
  } on FileSystemException {
    return null;
  }
}

/// Android owns the network request, respecting metered-data consent.
Future<File> downloadUpdate(
  UpdateInfo update,
  void Function(DownloadProgress) onProgress, {
  required bool mobileData,
}) async {
  final cached = await cachedUpdate(update);
  if (cached != null) return cached;
  final id = await UpdateBridge.startDownload(update.url.toString(), mobileData: mobileData);
  return _monitorDownload(update, id, onProgress);
}

/// Reattach to a system-owned download without enqueueing a new request or
/// changing the metered-data permission granted when it was started.
Future<File?> resumeUpdate(
  UpdateInfo update,
  void Function(DownloadProgress) onProgress,
) async {
  final id = await UpdateBridge.existingDownload(update.url.toString());
  if (id == null) return null;
  return _monitorDownload(update, id, onProgress);
}

Future<File> _monitorDownload(
  UpdateInfo update, int id, void Function(DownloadProgress) onProgress,
) async {
  final file = await _updateFile();
  var missing = 0;
  var complete = false;
  try {
    while (true) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final data = await UpdateBridge.downloadState(id);
      final state = data['state'];
      if (state == 'done') {
        if (!await _matches(file, update)) {
          throw const AppFailure('The downloaded update is damaged. Try again.');
        }
        complete = true;
        return file;
      }
      if (state == 'missing' || state == null) {
        // Some Android download providers take a moment to expose a new row.
        if (++missing < 6) continue;
        throw const AppFailure('The download was interrupted. Tap Update now to retry.');
      }
      missing = 0;
      if (state == 'failed') {
        throw AppFailure(updateDownloadError(data['reason'] as int?));
      }
      // Let Android wait for Wi-Fi or retry transient network failures.
      // Do not discard a background download simply because it is paused.
      final received = (data['received'] as int? ?? 0).clamp(0, 1 << 53).toInt();
      final reported = data['total'] as int? ?? 0;
      final total = reported > 0 ? reported : update.size;
      onProgress(DownloadProgress(
        receivedBytes: received,
        totalBytes: total,
        progress: total > 0 ? (received / total).clamp(0.0, 1.0).toDouble() : 0,
        waitingForNetwork: state == 'paused' || state == 'pending',
      ));
    }
  } finally {
    if (!complete) {
      try {
        await UpdateBridge.cancelDownload(id);
        if (await file.exists()) await file.delete();
      } catch (_) {
        // Keep the original download error.
      }
    }
  }
}
