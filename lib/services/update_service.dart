import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Set by the GitHub build (`--dart-define=BUILD=...`). 0 means a local build.
const appBuild = int.fromEnvironment('BUILD');

/// Set by GitHub Actions (`--dart-define=GITHUB_REPO=owner/repo`).
const githubRepo = String.fromEnvironment(
  'GITHUB_REPO',
  defaultValue: 'Sonucs12/NotesNav-app',
);

const _assetName = 'NotesNav.apk';
const _bufferFlushBytes = 256 * 1024; // 256 KB buffered disk writes
const _progressIntervalMs = 250; // UI updates throttled to 4 Hz
const _maxAttempts = 4;

class UpdateInfo {
  const UpdateInfo(this.build, this.url, this.digest);

  final int build;
  final Uri url;

  /// "sha256:..." as published by GitHub, when available.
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
  final latestUrl = 'https://api.github.com/repos/$githubRepo/releases/latest';
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client.getUrl(Uri.parse(latestUrl));
    request.headers.set(HttpHeaders.userAgentHeader, 'NotesNav');
    final response = await request.close().timeout(const Duration(seconds: 20));
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode == HttpStatus.notFound) return null;
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('GitHub replied ${response.statusCode}.');
    }
    final release = jsonDecode(body) as Map<String, dynamic>;
    final tag = release['tag_name'] as String? ?? '';
    final build = int.tryParse(tag.replaceFirst('build-', '')) ?? 0;
    if (build <= appBuild) return null;
    for (final item in (release['assets'] as List<dynamic>? ?? const [])) {
      final asset = item as Map<String, dynamic>;
      if (asset['name'] != _assetName) continue;
      final url = Uri.parse(asset['browser_download_url'] as String);
      if (url.scheme != 'https' || url.host != 'github.com') continue;
      return UpdateInfo(build, url, asset['digest'] as String?);
    }
    return null;
  } finally {
    client.close(force: true);
  }
}

/// Streams the GitHub release APK to a `.part` file using buffered 256 KB
/// writes, `Range` resume, automatic retry, and time-throttled progress UI
/// callbacks (250 ms), then verifies SHA-256 before moving to `NotesNav.apk`.
Future<File> downloadUpdate(
  UpdateInfo update,
  void Function(DownloadProgress progress) onProgress,
) async {
  final directory = await getTemporaryDirectory();
  final finalFile = File(p.join(directory.path, _assetName));
  final partFile = File(p.join(directory.path, '$_assetName.part'));

  // Reuse existing complete file if digest already matches.
  if (await finalFile.exists() && update.digest != null) {
    final actual = await sha256.bind(finalFile.openRead()).first;
    if (update.digest == 'sha256:$actual') {
      final size = await finalFile.length();
      onProgress(
        DownloadProgress(
          receivedBytes: size,
          totalBytes: size,
          bytesPerSecond: 0,
          progress: 1.0,
          etaSeconds: 0,
        ),
      );
      return finalFile;
    }
  }

  Object? lastError;
  for (var attempt = 1; attempt <= _maxAttempts; attempt++) {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..autoUncompress = false;
    RandomAccessFile? raf;
    try {
      var existingBytes = await partFile.exists() ? await partFile.length() : 0;
      final request = await client.getUrl(update.url);
      request.followRedirects = true;
      request.maxRedirects = 8;
      request.headers.set(HttpHeaders.userAgentHeader, 'NotesNav');
      if (existingBytes > 0) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=$existingBytes-');
      }

      final response =
          await request.close().timeout(const Duration(seconds: 30));

      if (response.statusCode == HttpStatus.requestedRangeNotSatisfiable) {
        if (await partFile.exists()) await partFile.delete();
        existingBytes = 0;
        throw const HttpException('Resetting range and retrying.');
      }

      final isPartial = response.statusCode == HttpStatus.partialContent;
      if (!isPartial && response.statusCode != HttpStatus.ok) {
        throw HttpException('Download failed (${response.statusCode}).');
      }

      if (!isPartial) {
        existingBytes = 0;
        raf = await partFile.open(mode: FileMode.write);
      } else {
        raf = await partFile.open(mode: FileMode.append);
      }

      final contentLength = response.contentLength;
      final totalBytes =
          contentLength > 0 ? existingBytes + contentLength : -1;

      var received = existingBytes;
      final buffer = BytesBuilder(copy: false);
      final sw = Stopwatch()..start();
      var lastEmitMs = 0;
      var lastEmitBytes = received;
      var smoothedBps = 0.0;

      final done = Completer<void>();
      Timer? idleTimer;
      void resetIdleTimer() {
        idleTimer?.cancel();
        idleTimer = Timer(const Duration(seconds: 30), () {
          if (!done.isCompleted) {
            done.completeError(
              TimeoutException('Download stalled for 30 seconds.'),
            );
          }
        });
      }

      resetIdleTimer();
      final sub = response.listen(
        (chunk) {
          resetIdleTimer();
          buffer.add(chunk);
          received += chunk.length;

          if (buffer.length >= _bufferFlushBytes) {
            raf!.writeFromSync(buffer.takeBytes());
          }

          final elapsedMs = sw.elapsedMilliseconds;
          if (elapsedMs - lastEmitMs >= _progressIntervalMs) {
            final dt = (elapsedMs - lastEmitMs) / 1000.0;
            final instantBps = dt > 0 ? (received - lastEmitBytes) / dt : 0.0;
            smoothedBps = smoothedBps == 0
                ? instantBps
                : (smoothedBps * 0.65) + (instantBps * 0.35);
            lastEmitMs = elapsedMs;
            lastEmitBytes = received;

            final progress = totalBytes > 0
                ? (received / totalBytes).clamp(0.0, 1.0)
                : 0.0;
            final eta = (totalBytes > 0 && smoothedBps > 0)
                ? ((totalBytes - received) / smoothedBps).round()
                : null;

            onProgress(
              DownloadProgress(
                receivedBytes: received,
                totalBytes: totalBytes,
                bytesPerSecond: smoothedBps,
                progress: progress,
                etaSeconds: eta,
              ),
            );
          }
        },
        onError: (Object err, StackTrace st) {
          idleTimer?.cancel();
          if (!done.isCompleted) done.completeError(err, st);
        },
        onDone: () {
          idleTimer?.cancel();
          if (!done.isCompleted) done.complete();
        },
        cancelOnError: true,
      );

      try {
        await done.future;
      } finally {
        idleTimer?.cancel();
        await sub.cancel();
      }

      if (buffer.length > 0) {
        raf.writeFromSync(buffer.takeBytes());
      }
      await raf.flush();
      await raf.close();
      raf = null;

      onProgress(
        DownloadProgress(
          receivedBytes: received,
          totalBytes: totalBytes > 0 ? totalBytes : received,
          bytesPerSecond: smoothedBps,
          progress: 1.0,
          etaSeconds: 0,
        ),
      );
      lastError = null;
      break;
    } catch (e) {
      lastError = e;
      await raf?.close();
      if (attempt < _maxAttempts) {
        await Future<void>.delayed(Duration(seconds: attempt));
      }
    } finally {
      client.close(force: true);
    }
  }

  if (lastError != null) {
    throw lastError;
  }

  final expected = update.digest;
  if (expected != null) {
    final actual = await sha256.bind(partFile.openRead()).first;
    if (expected != 'sha256:$actual') {
      await partFile.delete();
      throw const HttpException('The download is damaged. Try again.');
    }
  }

  if (await finalFile.exists()) {
    await finalFile.delete();
  }
  return partFile.rename(finalFile.path);
}
