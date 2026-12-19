import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'app_errors.dart';
import 'network_monitor.dart';
import 'premium_pdf_cipher.dart';

enum PdfTransferPhase { downloading, paused, waiting, retrying, finishing }

/// A resumable transfer for both the reader cache and offline downloads.
/// Free PDF partials stay in private storage; premium plaintext stays in memory.
class PdfTransfer {
  PdfTransfer({
    required this.openClient,
    required this.closeClient,
    required this.requireActive,
    required this.onChanged,
    this.retryDelay = const Duration(seconds: 2),
    this.maxRetries = 4,
    ValueListenable<bool?>? network,
  }) : network = network ?? NetworkMonitor.instance.online,
       _refreshNetwork = network == null ? NetworkMonitor.instance.refresh : null;

  final http.Client Function() openClient;
  final void Function(http.Client) closeClient;
  final void Function() requireActive;
  final void Function() onChanged;
  final Duration retryDelay;
  final int maxRetries;
  final ValueListenable<bool?> network;
  final Future<bool?> Function()? _refreshNetwork;
  PdfTransferPhase phase = PdfTransferPhase.downloading;
  int received = 0;
  int? total;
  bool _manual = false;
  bool _cancelled = false;
  bool _waitingForNetwork = false;
  bool _retrying = false;
  bool _blocked = false;
  int _networkEpoch = 0;
  bool get _offline => network.value == false;
  http.Client? _client;
  Completer<void>? _wake;

  double? get progress => total != null && total! > 0
      ? (received / total!).clamp(0.0, 1.0).toDouble() : null;

  ({int received, int? total, PdfTransferPhase phase})? _lastPublished;

  void _publish() {
    final next = (received: received, total: total, phase: phase);
    if (next == _lastPublished) return;
    _lastPublished = next;
    onChanged();
  }

  void _notify(PdfTransferPhase next) {
    phase = next;
    _publish();
  }

  void _signal() {
    final wake = _wake;
    if (wake != null && !wake.isCompleted) wake.complete();
  }

  void _release(http.Client client) {
    if (!identical(_client, client)) return;
    _client = null;
    closeClient(client);
  }

  void _abort() {
    final client = _client;
    if (client != null) _release(client);
    _signal();
  }

  void togglePause() {
    if (_cancelled || phase == PdfTransferPhase.finishing) return;
    if (_blocked && !_offline && !_manual) {
      // The waiting icon doubles as a manual retry when internet is available.
      _blocked = false;
      _signal();
      return;
    }
    _manual = !_manual;
    if (_manual) {
      // Keep the live response: await-for backpressure suspends reads
      // without throwing away bytes or requiring a Range-capable server.
      _notify(PdfTransferPhase.paused);
      _signal();
    } else {
      _notify(_offline || _waitingForNetwork ? PdfTransferPhase.waiting
          : _retrying ? PdfTransferPhase.retrying : PdfTransferPhase.downloading);
      _signal();
    }
  }

  void cancel() {
    _cancelled = true;
    _abort();
  }

  void _check() {
    requireActive();
    if (_cancelled) throw const AppFailure('PDF download closed.');
  }

  Future<void> _wait(Duration? delay) async {
    final wake = Completer<void>();
    _wake = wake;
    final timer = delay == null ? null : Timer(delay, _signal);
    try {
      await wake.future;
    } finally {
      timer?.cancel();
      if (identical(_wake, wake)) _wake = null;
    }
  }

  void _networkChanged() {
    if (_cancelled || phase == PdfTransferPhase.finishing) return;
    _blocked = false;
    if (_offline) {
      _networkEpoch++;
      _waitingForNetwork = true;
      _retrying = false;
      // Abort an active socket or backoff; committed bytes remain untouched.
      _abort();
      if (!_manual && phase != PdfTransferPhase.waiting) {
        _notify(PdfTransferPhase.waiting);
      }
    } else {
      _signal();
    }
  }

  void _checkAttempt(int epoch) {
    _check();
    if (_offline || epoch != _networkEpoch) throw const _RetryTransfer();
  }

  Future<void> _waitUntilReady() async {
    while (true) {
      _check();
      if (!_manual && !_offline && !_blocked) return;
      final next = _manual ? PdfTransferPhase.paused : PdfTransferPhase.waiting;
      if (_offline || _blocked) _waitingForNetwork = true;
      if (phase != next) _notify(next);
      if (_manual || _offline || _blocked) await _wait(null);
    }
  }

  Future<void> _waitWhilePaused(int epoch) async {
    _checkAttempt(epoch);
    while (_manual) {
      if (phase != PdfTransferPhase.paused) _notify(PdfTransferPhase.paused);
      _checkAttempt(epoch);
      if (_manual) await _wait(null);
      _checkAttempt(epoch);
    }
  }

  // A sufficiently old Last-Modified date can be a strong HTTP validator
  // when no entity tag exists. Never append an unvalidated partial response.
  static String? _validator(Map<String, String> headers) {
    final etag = headers['etag'];
    if (etag != null && etag.startsWith('"') && etag.endsWith('"')) return etag;
    if (etag != null) return null;
    final modified = headers['last-modified'];
    final date = headers['date'];
    if (modified == null || date == null) return null;
    try {
      if (HttpDate.parse(date).difference(HttpDate.parse(modified)).inSeconds >= 60) {
        return modified;
      }
    } catch (_) {}
    return null;
  }

  static bool _networkError(Object error) =>
      error is SocketException || error is http.ClientException ||
      error is TimeoutException || error is HttpException ||
      error is _RetryTransfer;

  Future<http.StreamedResponse> _request(http.Client client, Uri uri,
      int offset, String? validator) {
    final request = http.Request('GET', uri);
    request.headers['Accept-Encoding'] = 'identity';
    if (offset > 0 && validator != null) {
      request.headers['Range'] = 'bytes=$offset-';
      request.headers['If-Range'] = validator;
    }
    return client.send(request).timeout(const Duration(seconds: 20));
  }

  Future<http.StreamedResponse> _response(http.Client client, String url,
      int offset, String? validator, int epoch) async {
    _checkAttempt(epoch);
    var response = await _request(client, Uri.parse(url), offset, validator);
    _checkAttempt(epoch);
    if (response.statusCode == 200 &&
        (response.headers['content-type'] ?? '').toLowerCase().contains('text/html') &&
        url.contains('drive.google.com')) {
      final html = await http.ByteStream(response.stream.timeout(const Duration(seconds: 20))).bytesToString();
      _checkAttempt(epoch);
      final original = Uri.parse(url);
      final id = original.queryParameters['id'];
      final key = original.queryParameters['resourcekey'];
      if (original.host == 'drive.google.com' && id != null &&
          RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(id)) {
        final confirm = RegExp(r'confirm=([0-9A-Za-z_-]+)').firstMatch(html)?.group(1) ?? 't';
        final uuid = RegExp(r'uuid=([0-9A-Za-z_-]+)').firstMatch(html)?.group(1);
        final uri = Uri.https('drive.usercontent.google.com', '/download', {
          'id': id, 'export': 'download', 'confirm': confirm,
          if (key != null) 'resourcekey': key,
          if (uuid != null) 'uuid': uuid,
        });
        _checkAttempt(epoch);
        response = await _request(client, uri, offset, validator);
      }
    }
    return response;
  }

  /// Only append a range when the server confirms the exact byte offset and
  /// a strong entity validator. Otherwise safely restart instead of mixing files.
  Future<({int length, Uint8List? bytes})> download(
      String url, {required File partial, required bool premium}) async {
    final buffer = premium ? BytesBuilder(copy: false) : null;
    final header = <int>[];
    String? validator;
    var failures = 0;
    final uiClock = Stopwatch()..start();
    var lastUi = -250;
    _lastPublished = null;

    Future<void> reset() async {
      received = 0;
      total = null;
      validator = null;
      buffer?.clear();
      header.clear();
      if (await partial.exists()) await partial.delete();
      _publish();
    }

    network.addListener(_networkChanged);
    try {
      await reset();
      while (true) {
        await _waitUntilReady();
        final epoch = _networkEpoch;
        // Keep the waiting/retry state visible until actual incoming bytes.
        final offset = received;
        http.Client? client;
        RandomAccessFile? output;
        Object? failure;
        try {
          _checkAttempt(epoch);
          client = openClient();
          _client = client;
          final response = await _response(client, url, offset, validator, epoch);
          await _waitWhilePaused(epoch);
          final code = response.statusCode;
          if (code == 408 || code == 429 || code == 500 || code == 502 || code == 503 || code == 504) {
            throw const _RetryTransfer(server: true);
          }
          if (code == 416 && offset > 0) {
            await reset();
            throw const _RetryTransfer(restart: true);
          }
          if (code != 200 && code != 206) {
            throw const AppFailure('Could not download this PDF. Check access and try again.');
          }

          final encoding = response.headers['content-encoding'];
          final identity = encoding == null || encoding.toLowerCase() == 'identity';
          final strong = _validator(response.headers);
          final returnedValidator = validator?.startsWith('"') == true
              ? response.headers['etag'] : response.headers['last-modified'];
          int? end;
          if (code == 206) {
            final range = RegExp(r'^bytes (\d+)-(\d+)/(\d+)$')
                .firstMatch(response.headers['content-range'] ?? '');
            final start = int.tryParse(range?.group(1) ?? '');
            end = int.tryParse(range?.group(2) ?? '');
            final full = int.tryParse(range?.group(3) ?? '');
            if (offset == 0 || validator == null || !identity ||
                (returnedValidator != null && returnedValidator != validator) ||
                start != offset || end == null || full == null ||
                end < offset || end >= full || (total != null && total != full)) {
              if (offset == 0) throw const AppFailure('Invalid PDF download response.');
              await reset();
              throw const _RetryTransfer(restart: true);
            }
            total = full;
          } else {
            if (offset > 0) await reset();
            validator = identity ? strong : null;
            total = identity && (response.contentLength ?? 0) > 0
                ? response.contentLength : null;
          }

          if (premium && (total ?? 0) > PremiumPdfCipher.maxPdfBytes) {
            throw const AppFailure('Premium PDF exceeds the 32 MB viewer limit.');
          }
          if (!premium) {
            output = await partial.open(mode: FileMode.append);
          }
          _checkAttempt(epoch);
          if (!_waitingForNetwork && !_retrying) _publish();
          await for (final chunk in response.stream.timeout(const Duration(seconds: 20))) {
            await _waitWhilePaused(epoch);
            if (header.length < 4) {
              header.addAll(chunk.take(4 - header.length));
              if (header.length == 4 && String.fromCharCodes(header) != '%PDF') {
                throw const AppFailure('This link does not contain a valid PDF.');
              }
            }
            if (premium && received + chunk.length > PremiumPdfCipher.maxPdfBytes) {
              throw const AppFailure('Premium PDF exceeds the 32 MB viewer limit.');
            }
            if ((total != null && received + chunk.length > total!) ||
                (end != null && received + chunk.length > end + 1)) {
              throw const AppFailure('Invalid PDF download length.');
            }
            buffer?.add(chunk);
            if (output != null) await output.writeFrom(chunk);
            received += chunk.length;
            _checkAttempt(epoch);
            if (chunk.isNotEmpty && (_waitingForNetwork || _retrying)) {
              _waitingForNetwork = false;
              _retrying = false;
              if (!_manual) _notify(PdfTransferPhase.downloading);
            }
            if (chunk.isNotEmpty) failures = 0;
            final now = uiClock.elapsedMilliseconds;
            if (now - lastUi >= 250 && !_manual) {
              lastUi = now;
              _publish();
            }
          }
          await _waitWhilePaused(epoch);
          if (output != null) await output.flush();
          await _waitWhilePaused(epoch);
          if (total != null && received != total) throw const _RetryTransfer();
          if (end != null && received != end + 1) throw const _RetryTransfer();
          if (header.length < 4 || String.fromCharCodes(header) != '%PDF') {
            throw const AppFailure('This link does not contain a valid PDF.');
          }
          _notify(PdfTransferPhase.finishing);
          return (length: received, bytes: buffer?.takeBytes());
        } catch (error) {
          requireActive();
          if (_cancelled) rethrow;
          if (epoch == _networkEpoch && !_offline && !_networkError(error)) rethrow;
          failure = error;
        } finally {
          try {
            await output?.close();
          } finally {
            if (client != null) _release(client);
          }
        }
        _check();
        // A socket can fail before Android delivers the callback. Query the
        // OS once locally, never poll or send an internet probe.
        if (epoch == _networkEpoch && !_offline) await _refreshNetwork?.call();
        _check();
        if (_offline || epoch != _networkEpoch) {
          // A real disconnect never spends a retry or starts a timer.
          _waitingForNetwork = true;
          failures = 0;
          continue;
        }
        final retry = failure is _RetryTransfer ? failure : null;
        final serverFailure = retry?.server == true;
        final safeRestart = retry?.restart == true;
        // A known Android connection failure waits for an OS network event
        // immediately. Only genuine server errors, safe range restarts and
        // platforms with unknown connectivity use bounded recovery.
        if (failures >= maxRetries ||
            (network.value != null && !serverFailure && !safeRestart)) {
          _blocked = true;
          _waitingForNetwork = true;
          _retrying = false;
          failures = 0;
          if (!_manual && phase != PdfTransferPhase.waiting) {
            _notify(PdfTransferPhase.waiting);
          }
          continue;
        }
        _waitingForNetwork = false;
        _retrying = true;
        final multiplier = [1, 2, 4, 8][failures.clamp(0, 3).toInt()];
        failures++;
        if (_manual) continue;
        if (phase != PdfTransferPhase.retrying) _notify(PdfTransferPhase.retrying);
        _check();
        if (!_offline && !_manual && epoch == _networkEpoch) {
          await _wait(retryDelay * multiplier);
        }
      }
    } finally {
      network.removeListener(_networkChanged);
      buffer?.clear();
      final client = _client;
      if (client != null) _release(client);
    }
  }
}

class _RetryTransfer implements Exception {
  const _RetryTransfer({this.server = false, this.restart = false});
  final bool server;
  final bool restart;
}
