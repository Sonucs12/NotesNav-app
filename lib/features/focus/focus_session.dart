import 'package:flutter/services.dart';

class FocusSession {
  FocusSession(Map<Object?, Object?> data)
      : enabled = data['enabled'] == true,
        apps = Map<String, String>.from(data['apps'] as Map),
        selected = Set<String>.from(data['selected'] as List),
        minutes = data['duration'] as int,
        dailyMinutes = data['dailyMinutes'] as int,
        schedule = data['schedule'] as int,
        end = data['end'] as int,
        pause = data['pause'] as int,
        next = data['next'] as int,
        studyMs = data['studyMs'] as int? ?? 0,
        sessionMs = data['sessionMs'] as int? ?? 1500000,
        attempts = data['attempts'] as int;

  final bool enabled;
  final Map<String, String> apps;
  final Set<String> selected;
  final int studyMs, sessionMs;
  final int minutes, dailyMinutes, schedule, end, pause, next, attempts;

  bool get active => end > 0;
  bool get resting => pause > DateTime.now().millisecondsSinceEpoch;
  static const channel = MethodChannel('notesnav/focus');

  static Future<FocusSession> request(String action, {Set<String>? apps,
      int? minutes, int? schedule}) async {
    final data = await channel.invokeMapMethod<Object?, Object?>(action, {
      'selected': apps?.toList(), 'duration': minutes, 'schedule': schedule,
    }).timeout(const Duration(seconds: 5));
    return FocusSession(data!);
  }
}
