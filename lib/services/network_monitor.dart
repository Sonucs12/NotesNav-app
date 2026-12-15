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
  static const _status = MethodChannel('notesnav/network_status');
  int _revision = 0;

  final _online = ValueNotifier<bool?>(null);
  ValueListenable<bool?> get online => _online;
  StreamSubscription<dynamic>? _subscription;

  /// Read Android's local network state on demand; never sends a web request.
  /// A newer callback takes precedence over an in-flight status response.
  Future<bool?> refresh() async {
    if (!Platform.isAndroid) return _online.value;
    final revision = _revision;
    try {
      final value = await _status.invokeMethod<bool>('isOnline')
          .timeout(const Duration(seconds: 2));
      if (_revision == revision && value != null) _online.value = value;
    } catch (_) {
      // Keep the last event if the status bridge is unavailable.
    }
    return _online.value;
  }

  Future<void> start() async {
    if (!Platform.isAndroid || _subscription != null) return;
    final ready = Completer<void>();
    void markReady() {
      if (!ready.isCompleted) ready.complete();
    }
    _subscription = _channel.receiveBroadcastStream().listen((event) {
      if (event is bool) {
        _revision++;
        _online.value = event;
      }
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
