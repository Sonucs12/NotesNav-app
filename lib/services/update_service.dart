import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'update_bridge.dart';

const appBuild = int.fromEnvironment('BUILD');
const githubRepo = String.fromEnvironment(
  'GITHUB_REPO',
  defaultValue: 'Sonucs12/NotesNav-app',
);
const _assetName = 'NotesNav.apk';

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
    required this.bytesPerSecond,
    required this.progress,
    this.etaSeconds,
  });

  final int receivedBytes;
  final int totalBytes;
  final double bytesPerSecond;
  final double progress;
  final int? etaSeconds;
}

Future<UpdateInfo?> findUpdate() async {
  if (githubRepo.isEmpty) return null;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client.getUrl(
      Uri.parse('https://api.github.com/repos/$githubRepo/releases/latest'),
    );
    request.headers.set(HttpHeaders.userAgentHeader, 'NotesNav');
    final response = await request.close().timeout(const Duration(seconds: 20));
    final body = await response.transform(utf8.decoder).join()
        .timeout(const Duration(seconds: 20));
    if (response.statusCode == HttpStatus.notFound) return null;
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('GitHub replied ${response.statusCode}.');
    }
    final release = jsonDecode(body) as Map<String, dynamic>;
    final tag = release['tag_name'] as String? ?? '';
    final build = int.tryParse(tag.replaceFirst('build-', '')) ?? 0;
    if (build <= appBuild) return null;
    for (final item in release['assets'] as List<dynamic>? ?? const []) {
      final asset = item as Map<String, dynamic>;
      if (asset['name'] != _assetName) continue;
      final url = Uri.parse(asset['browser_download_url'] as String);
      if (url.scheme != 'https' || url.host != 'github.com') continue;
      return UpdateInfo(build, url, asset['size'] as int? ?? 0,
          asset['digest'] as String?);
    }
    return null;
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
  final file = await _updateFile();
  final id = await UpdateBridge.startDownload(update.url.toString(), mobileData: mobileData);
  final clock = Stopwatch()..start();
  var previousBytes = 0;
  var previousMs = 0;
  var speed = 0.0;
  var waiting = 0;
  var complete = false;
  try {
    while (true) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final data = await UpdateBridge.downloadState(id);
      final state = data['state'];
      if (state == 'done') {
        if (!await _matches(file, update)) {
          throw const HttpException('The download is damaged. Try again.');
        }
        complete = true;
        return file;
      }
      if (state == 'failed' || state == null) {
        throw HttpException('Download failed (${data['reason'] ?? 'unknown'}).');
      }
      if (state == 'pending' || state == 'paused') {
        if (++waiting >= 240) {
          throw const HttpException('No usable network. Try again.');
        }
        speed = 0;
      } else {
        waiting = 0;
      }
      final received = (data['received'] as int? ?? 0).clamp(0, 1 << 53).toInt();
      final reported = data['total'] as int? ?? 0;
      final total = reported > 0 ? reported : update.size;
      final now = clock.elapsedMilliseconds;
      final dt = (now - previousMs) / 1000;
      if (state == 'running' && dt > 0) {
        final instant = (received - previousBytes).clamp(0, 1 << 53) / dt;
        speed = speed == 0 ? instant : speed * 0.65 + instant * 0.35;
      }
      previousBytes = received;
      previousMs = now;
      onProgress(DownloadProgress(
        receivedBytes: received,
        totalBytes: total,
        bytesPerSecond: speed,
        progress: total > 0 ? (received / total).clamp(0.0, 1.0).toDouble() : 0,
        etaSeconds: total > received && speed > 0 ? ((total - received) / speed).ceil() : null,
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
