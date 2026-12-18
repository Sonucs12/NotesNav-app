import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Web parity: 40 ms for correct, 35 ms on / 40 ms off / 35 ms on for wrong.
class QuizVibration {
  static const _channel = MethodChannel('notesnav/quiz_vibration');

  // The web player uses navigator.vibrate(40) and [35, 40, 35].
  static const correctPattern = <int>[40];
  static const wrongPattern = <int>[35, 40, 35];

  static Future<void> correct() => answer(isCorrect: true);
  static Future<void> wrong() => answer(isCorrect: false);
  static Future<void> answer({required bool isCorrect}) => _play(isCorrect);

  static Future<void> _play(bool correct) async {
    if (kIsWeb) return;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        await _channel.invokeMethod<void>(correct ? 'correct' : 'wrong',
          correct ? correctPattern : wrongPattern);
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        // iOS system haptics do not expose arbitrary millisecond waveforms.
        if (correct) {
          await HapticFeedback.lightImpact();
        } else {
          await HapticFeedback.mediumImpact();
          await Future<void>.delayed(Duration(milliseconds: wrongPattern[0] + wrongPattern[1]));
          await HapticFeedback.mediumImpact();
        }
      }
    } catch (_) {
      // Feedback is optional and must never block answering.
    }
  }
}
