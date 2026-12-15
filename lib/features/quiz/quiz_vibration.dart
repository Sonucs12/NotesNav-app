import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Web parity: 40 ms for correct, 35 ms on / 40 ms off / 35 ms on for wrong.
class QuizVibration {
  static const _channel = MethodChannel('notesnav/quiz_vibration');

  static Future<void> correct() => _play(true);
  static Future<void> wrong() => _play(false);

  static Future<void> _play(bool correct) async {
    if (kIsWeb) return;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        await _channel.invokeMethod<void>(correct ? 'correct' : 'wrong');
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        // iOS system haptics do not expose arbitrary millisecond waveforms.
        if (correct) {
          await HapticFeedback.lightImpact();
        } else {
          await HapticFeedback.mediumImpact();
          await Future<void>.delayed(const Duration(milliseconds: 75));
          await HapticFeedback.mediumImpact();
        }
      }
    } catch (_) {
      // Feedback is optional and must never block answering.
    }
  }
}
