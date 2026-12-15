import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// One shared native subscription. Null means the platform cannot report
/// validated connectivity; transfers then use bounded transport retries.
class NetworkMonitor {
  NetworkMonitor._();
  static final instance = NetworkMonitor._();
  static const _channel = EventChannel('notesnav/network');

  final _online = ValueNotifier<bool?>(null);
  ValueListenable<bool?> get online => _online;
  StreamSubscription<dynamic>? _subscription;

  Future<void> start() async {
    if (!Platform.isAndroid || _subscription != null) return;
    final ready = Completer<void>();
    void markReady() {
      if (!ready.isCompleted) ready.complete();
    }
    _subscription = _channel.receiveBroadcastStream().listen((event) {
      if (event is bool) _online.value = event;
      markReady();
    }, onError: (Object error) {
      _online.value = null;
      markReady();
    }, onDone: () {
      _online.value = null;
      markReady();
    });
    // Never block startup indefinitely if a native channel is unavailable.
    await ready.future.timeout(const Duration(seconds: 2), onTimeout: () {});
  }
}
