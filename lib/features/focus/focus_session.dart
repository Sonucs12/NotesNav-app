import 'package:flutter/services.dart';

import 'grove_state.dart';

class FocusSession {
  FocusSession(Map<Object?, Object?> data)
      : notifications = data['notifications'] != false,
        commitment = data['commitment'] == true,
        locked = data['locked'] == true,
        secure = data['secure'] == true,
        grove = GroveState(data),
        completionId = data['completionId'] as int? ?? 0,
        completionTrees = data['completionTrees'] as int? ?? 0,
        completionApps = Set<String>.from(data['completionApps'] as List? ?? const []),
        enabled = data['enabled'] == true,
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
        blockedApps = Set<String>.from(data['blockedApps'] as List? ?? const []),
        attempts = data['attempts'] as int;

  final bool enabled, notifications, commitment, locked, secure;
  final GroveState grove;
  int get trees => grove.trees;
  final Map<String, String> apps;
  final Set<String> selected, blockedApps, completionApps;
  final int completionId, completionTrees;
  final int studyMs, sessionMs;
  final int minutes, dailyMinutes, schedule, end, pause, next, attempts;

  bool get active => end > 0;
  bool get resting => pause > DateTime.now().millisecondsSinceEpoch;
  static const channel = MethodChannel('notesnav/focus');

  static Future<FocusSession> request(String action, {Set<String>? apps,
      int? minutes, int? schedule, bool? on}) async {
    final request = channel.invokeMapMethod<Object?, Object?>(action, {
      'on': on, 'selected': apps?.toList(), 'duration': minutes, 'schedule': schedule,
    });
    final data = await (action == 'start' || action == 'exit'
        ? request : request.timeout(const Duration(seconds: 5)));
    return FocusSession(data!);
  }
}
