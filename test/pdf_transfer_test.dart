import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:notesnav_app/services/pdf_transfer.dart';

class _Client extends http.BaseClient {
  _Client(this.respond);
  final Future<http.StreamedResponse> Function(http.BaseRequest) respond;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => respond(request);
  @override
  void close() {}
}

void main() {
  test('interrupted PDF resumes at validated byte range', () async {
    final root = await Directory.systemTemp.createTemp('pdf-resume-');
    addTearDown(() => root.delete(recursive: true));
    final file = File('${root.path}/file.part');
    final bytes = '%PDF-1.7\nexample'.codeUnits;
    final phases = <PdfTransferPhase>[];
    var requests = 0;
    late final PdfTransfer job;
    job = PdfTransfer(
      openClient: () => _Client((request) async {
        requests++;
        if (requests == 1) {
          Stream<List<int>> body() async* {
            yield bytes.take(8).toList();
            throw const SocketException('offline');
          }
          return http.StreamedResponse(body(), 200, contentLength: bytes.length,
            headers: {'etag': '"stable"'});
        }
        expect(request.headers['range'], 'bytes=8-');
        expect(request.headers['if-range'], '"stable"');
        return http.StreamedResponse(Stream.value(bytes.skip(8).toList()), 206,
          contentLength: bytes.length - 8, headers: {
            'etag': '"stable"', 'content-range': 'bytes 8-${bytes.length - 1}/${bytes.length}',
          });
      }),
      closeClient: (client) => client.close(),
      requireActive: () {},
      onChanged: () => phases.add(job.phase),
      retryDelay: Duration.zero,
    );
    final result = await job.download('https://example.com/test.pdf', partial: file, premium: false);
    expect(result.length, bytes.length);
    expect(file.readAsBytesSync(), bytes);
    expect(requests, 2);
    expect(phases, contains(PdfTransferPhase.retrying));
    final waiting = phases.indexOf(PdfTransferPhase.retrying);
    expect(phases.skip(waiting + 1).first, PdfTransferPhase.downloading);
    expect(job.phase, PdfTransferPhase.finishing);
  });

  test('offline at start makes no requests and respects manual pause', () async {
    final root = await Directory.systemTemp.createTemp('pdf-offline-start-');
    addTearDown(() => root.delete(recursive: true));
    final network = ValueNotifier<bool?>(false);
    addTearDown(network.dispose);
    final bytes = '%PDF-1.7\nexample'.codeUnits;
    final waiting = Completer<void>();
    var requests = 0;
    late final PdfTransfer job;
    job = PdfTransfer(
      network: network,
      openClient: () => _Client((request) async {
        requests++;
        return http.StreamedResponse(Stream.value(bytes), 200,
            contentLength: bytes.length);
      }),
      closeClient: (client) => client.close(),
      requireActive: () {},
      onChanged: () {
        if (job.phase == PdfTransferPhase.waiting && !waiting.isCompleted) {
          waiting.complete();
        }
      },
      retryDelay: Duration.zero,
    );
    final future = job.download('https://example.com/test.pdf',
        partial: File('${root.path}/file.part'), premium: false);
    await waiting.future;
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(requests, 0);
    job.togglePause();
    network.value = true;
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(requests, 0);
    expect(job.phase, PdfTransferPhase.paused);
    job.togglePause();
    expect((await future).length, bytes.length);
    expect(requests, 1);
  });

  test('disconnect preserves bytes without retries until network returns', () async {
    final root = await Directory.systemTemp.createTemp('pdf-offline-range-');
    addTearDown(() => root.delete(recursive: true));
    final file = File('${root.path}/file.part');
    final network = ValueNotifier<bool?>(true);
    addTearDown(network.dispose);
    final bytes = '%PDF-1.7\nexample'.codeUnits;
    final waiting = Completer<void>();
    var requests = 0;
    late final PdfTransfer job;
    job = PdfTransfer(
      network: network,
      openClient: () => _Client((request) async {
        requests++;
        if (requests == 1) {
          Stream<List<int>> body() async* {
            yield bytes.take(8).toList();
            network.value = false;
            throw const SocketException('offline');
          }
          return http.StreamedResponse(body(), 200, contentLength: bytes.length,
              headers: {'etag': '"stable"'});
        }
        expect(request.headers['range'], 'bytes=8-');
        expect(request.headers['if-range'], '"stable"');
        return http.StreamedResponse(Stream.value(bytes.skip(8).toList()), 206,
            contentLength: bytes.length - 8, headers: {
              'etag': '"stable"',
              'content-range': 'bytes 8-${bytes.length - 1}/${bytes.length}',
            });
      }),
      closeClient: (client) => client.close(),
      requireActive: () {},
      onChanged: () {
        if (job.phase == PdfTransferPhase.waiting && !waiting.isCompleted) {
          waiting.complete();
        }
      },
      retryDelay: const Duration(hours: 1),
    );
    final future = job.download('https://example.com/test.pdf',
        partial: file, premium: false);
    await waiting.future;
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(requests, 1);
    expect(job.received, 8);
    network.value = true;
    expect((await future.timeout(const Duration(seconds: 3))).length, bytes.length);
    expect(requests, 2);
    expect(await file.readAsBytes(), bytes);
  });

  test('online server errors wait without discarding the transfer after bounded retries', () async {
    final root = await Directory.systemTemp.createTemp('pdf-server-retry-');
    addTearDown(() => root.delete(recursive: true));
    final network = ValueNotifier<bool?>(true);
    addTearDown(network.dispose);
    var requests = 0;
    final waiting = Completer<void>();
    final bytes = '%PDF-1.7\nexample'.codeUnits;
    late final PdfTransfer job;
    job = PdfTransfer(
      network: network,
      openClient: () => _Client((request) async {
        requests++;
        if (requests <= 3) {
          return http.StreamedResponse(const Stream<List<int>>.empty(), 503);
        }
        return http.StreamedResponse(Stream.value(bytes), 200,
            contentLength: bytes.length);
      }),
      closeClient: (client) => client.close(),
      requireActive: () {},
      onChanged: () {
        if (job.phase == PdfTransferPhase.waiting && !waiting.isCompleted) waiting.complete();
      },
      retryDelay: Duration.zero,
      maxRetries: 2,
    );
    final future = job.download('https://example.com/test.pdf',
        partial: File('${root.path}/file.part'), premium: false);
    await waiting.future;
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(requests, 3);
    expect(job.phase, PdfTransferPhase.waiting);
    network.value = false;
    network.value = true;
    expect((await future.timeout(const Duration(seconds: 3))).length, bytes.length);
    expect(requests, 4);
  });

  test('socket fails before offline callback, waits for reconnect without polling', () async {
    final root = await Directory.systemTemp.createTemp('pdf-callback-delay-');
    addTearDown(() => root.delete(recursive: true));
    final network = ValueNotifier<bool?>(true);
    addTearDown(network.dispose);
    final waiting = Completer<void>();
    final bytes = '%PDF-1.7\nexample'.codeUnits;
    final file = File('${root.path}/file.part');
    var requests = 0;
    late final PdfTransfer job;
    job = PdfTransfer(
      network: network,
      openClient: () => _Client((request) async {
        requests++;
        if (requests == 1) {
          Stream<List<int>> body() async* {
            yield bytes.take(8).toList();
            throw const SocketException('disconnected before callback');
          }
          return http.StreamedResponse(body(), 200, contentLength: bytes.length,
              headers: {'etag': '"stable"'});
        }
        expect(request.headers['range'], 'bytes=8-');
        return http.StreamedResponse(Stream.value(bytes.skip(8).toList()), 206,
            headers: {'etag': '"stable"',
              'content-range': 'bytes 8-${bytes.length - 1}/${bytes.length}'});
      }),
      closeClient: (client) => client.close(),
      requireActive: () {},
      onChanged: () {
        if (job.phase == PdfTransferPhase.waiting && !waiting.isCompleted) waiting.complete();
      },
      retryDelay: Duration.zero,
    );
    final future = job.download('https://example.com/test.pdf', partial: file, premium: false);
    await waiting.future;
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(requests, 1);
    expect(job.received, 8);
    network.value = false;
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(requests, 1);
    network.value = true;
    expect((await future.timeout(const Duration(seconds: 3))).length, bytes.length);
    expect(await file.readAsBytes(), bytes);
  });

  test('cancel while offline wakes the transfer without a request', () async {
    final root = await Directory.systemTemp.createTemp('pdf-offline-cancel-');
    addTearDown(() => root.delete(recursive: true));
    final network = ValueNotifier<bool?>(false);
    addTearDown(network.dispose);
    final waiting = Completer<void>();
    var requests = 0;
    late final PdfTransfer job;
    job = PdfTransfer(
      network: network,
      openClient: () {
        requests++;
        throw StateError('Unexpected request');
      },
      closeClient: (client) => client.close(),
      requireActive: () {},
      onChanged: () {
        if (job.phase == PdfTransferPhase.waiting && !waiting.isCompleted) {
          waiting.complete();
        }
      },
    );
    final future = job.download('https://example.com/test.pdf',
        partial: File('${root.path}/file.part'), premium: false);
    final assertion = expectLater(future, throwsA(anything));
    await waiting.future;
    job.cancel();
    await assertion;
    expect(requests, 0);
  });

  test('manual pause retains live response when range is unsupported', () async {
    final root = await Directory.systemTemp.createTemp('pdf-pause-range-');
    addTearDown(() => root.delete(recursive: true));
    final file = File('${root.path}/file.part');
    final bytes = '%PDF-1.7\nprivate'.codeUnits;
    final paused = Completer<void>();
    var requests = 0;
    late final PdfTransfer job;
    job = PdfTransfer(
      openClient: () => _Client((request) async {
        requests++;
        expect(request.headers['range'], isNull);
        Stream<List<int>> body() async* {
          yield bytes.take(8).toList();
          yield bytes.skip(8).toList();
        }
        return http.StreamedResponse(body(), 200, contentLength: bytes.length);
      }),
      closeClient: (client) => client.close(),
      requireActive: () {},
      onChanged: () {
        if (job.received >= 8 && requests == 1 && !paused.isCompleted) {
          paused.complete();
          job.togglePause();
        }
      },
      retryDelay: Duration.zero,
    );
    final future = job.download('https://example.com/test.pdf', partial: file, premium: false);
    await paused.future;
    expect(job.phase, PdfTransferPhase.paused);
    expect(requests, 1);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(job.received, 8);
    job.togglePause();
    final result = await future;
    expect(requests, 1);
    expect(result.length, bytes.length);
    expect(file.readAsBytesSync(), bytes);
  });

  test('manual pause waits for resume and keeps premium PDF in memory', () async {
    final root = await Directory.systemTemp.createTemp('pdf-pause-');
    addTearDown(() => root.delete(recursive: true));
    final file = File('${root.path}/file.part');
    final bytes = '%PDF-1.7\nprivate'.codeUnits;
    var requests = 0;
    late final PdfTransfer job;
    job = PdfTransfer(
      openClient: () => _Client((request) async {
        requests++;
        expect(request.headers['range'], isNull);
        return http.StreamedResponse(Stream.value(bytes), 200,
          contentLength: bytes.length);
      }),
      closeClient: (client) => client.close(),
      requireActive: () {},
      onChanged: () {},
      retryDelay: Duration.zero,
    );
    job.togglePause();
    final future = job.download('https://example.com/test.pdf', partial: file, premium: true);
    await Future<void>.delayed(Duration.zero);
    expect(requests, 0);
    expect(job.phase, PdfTransferPhase.paused);
    job.togglePause();
    final result = await future;
    expect(requests, 1);
    expect(result.bytes, bytes);
    expect(file.existsSync(), isFalse);
  });
}
