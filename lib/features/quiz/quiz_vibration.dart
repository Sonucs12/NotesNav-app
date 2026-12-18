import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Distinct native answer pulses, long enough for slower vibration motors.
class QuizVibration {
  static const _channel = MethodChannel('notesnav/quiz_vibration');

  // Slightly longer than the web pulses so Android motors can spin up.
  static const correctPattern = <int>[75];
  static const wrongPattern = <int>[65, 55, 85];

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
          await HapticFeedback.mediumImpact();
        } else {
          await HapticFeedback.heavyImpact();
          await Future<void>.delayed(Duration(milliseconds: wrongPattern[0] + wrongPattern[1]));
          await HapticFeedback.heavyImpact();
        }
      }
    } catch (_) {
      // Feedback is optional and must never block answering.
    }
  }
}
