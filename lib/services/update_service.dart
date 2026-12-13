import 'dart:convert';
import 'dart:io';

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

class UpdateInfo {
  const UpdateInfo(this.build, this.url, this.digest);

  final int build;
  final Uri url;

  /// "sha256:..." as published by GitHub, when available.
  final String? digest;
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

Future<File> downloadUpdate(
  UpdateInfo update,
  void Function(double progress) onProgress,
) async {
  final directory = await getTemporaryDirectory();
  final file = File(p.join(directory.path, _assetName));
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  IOSink? sink;
  try {
    final request = await client.getUrl(update.url);
    request.headers.set(HttpHeaders.userAgentHeader, 'NotesNav');
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('Download failed (${response.statusCode}).');
    }
    var received = 0;
    var shown = 0.0;
    sink = file.openWrite();
    await sink.addStream(
      response.timeout(const Duration(seconds: 30)).map((chunk) {
        received += chunk.length;
        final progress = response.contentLength > 0
            ? received / response.contentLength
            : 0.0;
        if (progress - shown >= 0.01) {
          shown = progress;
          onProgress(progress);
        }
        return chunk;
      }),
    );
  } finally {
    await sink?.close();
    client.close(force: true);
  }
  final expected = update.digest;
  if (expected != null) {
    final actual = await sha256.bind(file.openRead()).first;
    if (expected != 'sha256:$actual') {
      await file.delete();
      throw const HttpException('The download is damaged. Try again.');
    }
  }
  return file;
}
