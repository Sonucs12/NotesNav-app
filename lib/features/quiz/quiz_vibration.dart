import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Distinct native answer pulses, long enough for slower vibration motors.
class QuizVibration {
  static const _channel = MethodChannel('notesnav/quiz_vibration');

  // Slightly longer than the web pulses so Android motors can spin up.
  static const correctPattern = <int>[110];
  static const wrongPattern = <int>[100, 70, 140];

  static Future<void> correct() => answer(isCorrect: true);
  static Future<void> wrong() => answer(isCorrect: false);
  static Future<void> answer({required bool isCorrect}) => _play(isCorrect);

  static Future<void> _play(bool correct) async {
    if (kIsWeb) return;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        try {
          final status = await _channel.invokeMethod<String>(correct ? 'correct' : 'wrong',
            correct ? correctPattern : wrongPattern);
          if (status == 'failed') await _fallback(correct);
        } on PlatformException {
          await _fallback(correct);
        } on MissingPluginException {
          await _fallback(correct);
        }
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        // iOS system haptics do not expose arbitrary millisecond waveforms.
        await _fallback(correct);
      }
    } catch (_) {
      // Feedback is optional and must never block answering.
    }
  }

  static Future<void> _fallback(bool correct) async {
    if (correct) {
      await HapticFeedback.mediumImpact();
    } else {
      await HapticFeedback.heavyImpact();
      await Future<void>.delayed(Duration(milliseconds: wrongPattern[0] + wrongPattern[1]));
      await HapticFeedback.heavyImpact();
    }
  }
}
