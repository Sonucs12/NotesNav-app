import 'dart:async';

import 'reading_position_store.dart';

/// Owns persistence for one reader, independent of rendering and scroll state.
/// Coalesces rapid page changes into one checkpoint every 750 ms, and flushes
/// the last page on close/background. No per-frame state or rebuilds.
class ReadingSession {
  ReadingSession({required this.store, required this.documentId, required this.active,
    this.checkpointInterval = const Duration(milliseconds: 750),
    int Function()? clock}) : _clock = clock ?? _now;

  final ReadingPositionStore store;
  final String documentId;
  final bool Function() active;
  final Duration checkpointInterval;
  final int Function() _clock;
  static int _now() => DateTime.now().microsecondsSinceEpoch;

  Future<void>? _prepared;
  ReadingPosition? _position, _pending;
  Timer? _timer;
  int _total = 0;
  bool _closed = false;

  Future<void> prepare() => _prepared ??= _load();
  Future<void> _load() async {
    try {
      final saved = await store.read(documentId);
      if (!_closed && active()) _position = saved;
    } catch (_) {
      // A failed local preference read must never prevent opening a PDF.
    }
  }

  int initialPage(int total) => _position?.pageFor(total) ?? 1;

  /// Called only once PDF layout is ready. Ignore early page-change callbacks
  /// from the viewer while it positions the document at its initial page.
  void ready(int total) {
    if (_closed || !active() || total <= 0 || _total == total) return;
    final page = initialPage(total);
    _total = total;
    _record(page);
  }

  void pageChanged(int? page) {
    if (_closed || !active() || _total <= 0 || page == null ||
        page < 1 || page > _total || _position?.page == page) return;
    _record(page);
  }

  void _record(int page) {
    final previous = _position?.updatedAt ?? 0;
    final now = _clock();
    _position = _pending = ReadingPosition(page: page, total: _total,
      updatedAt: now > previous ? now : previous + 1);
    _timer ??= Timer(checkpointInterval, () => unawaited(flush()));
  }

  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    final pending = _pending;
    _pending = null;
    if (pending == null || !active()) return;
    try {
      await store.save(documentId, pending, active);
    } catch (_) {
      // Persistence is best effort, never an error in the reader.
    }
  }

  void viewerReset() {
    _total = 0;
    unawaited(flush());
  }

  void close() {
    if (_closed) return;
    _closed = true;
    unawaited(flush());
  }

  /// Account change: discard unflushed progress; no write into another session.
  void cancel() {
    _closed = true;
    _timer?.cancel();
    _timer = null;
    _pending = null;
  }
}
