import 'dart:async';
import 'package:flutter/foundation.dart';

import 'focus_session.dart';

/// Only publishes minute-level presentation changes, and only while a live
/// timer can accrue growth. It never requests the native channel or saves data.
class GroveGrowthClock extends ValueNotifier<int> {
  GroveGrowthClock() : super(0);
  FocusSession? _session;
  Timer? _timer;
  bool _foreground = true;

  void update(FocusSession session, {required bool foreground}) {
    _session = session;
    _foreground = foreground;
    _tick();
  }

  void suspend() {
    _foreground = false;
    _timer?.cancel();
  }

  void _tick() {
    _timer?.cancel();
    final session = _session;
    if (session == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final growth = session.projectedGroveMs(now);
    value = growth ~/ 60000 * 60000;
    if (!_foreground || !session.active || session.snapshotAt <= 0 || now >= session.end) return;
    final resumes = session.growthResumesAt;
    final wait = (resumes > now ? resumes - now : 0) + 60000 - growth % 60000;
    final remaining = session.end - now;
    _timer = Timer(Duration(milliseconds: wait < remaining ? wait : remaining), _tick);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
