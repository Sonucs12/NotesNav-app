import 'package:flutter/services.dart';

import 'grove_state.dart';

class FocusAppBreak {
  const FocusAppBreak({required this.until, required this.duration});
  final int until, duration;

  int secondsLeft(int now) => ((until - now + 999) ~/ 1000).clamp(0, duration ~/ 1000).toInt();
  double fractionLeft(int now) => duration <= 0 ? 0 :
      ((until - now) / duration).clamp(0.0, 1.0).toDouble();
  bool activeAt(int now) => until > now;
}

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
        activeApps = Set<String>.from(data['activeApps'] as List? ?? data['selected'] as List),
        appBreaks = _parseBreaks(data),
        minutes = data['duration'] as int,
        dailyMinutes = data['dailyMinutes'] as int,
        schedule = data['schedule'] as int,
        end = data['end'] as int,
        pause = data['pause'] as int,
        next = data['next'] as int,
        studyMs = data['studyMs'] as int? ?? 0,
        snapshotAt = data['snapshotAt'] as int? ?? 0,
        sessionMs = data['sessionMs'] as int? ?? 1500000,
        blockedApps = Set<String>.from(data['blockedApps'] as List? ?? const []),
        attempts = data['attempts'] as int;

  final bool enabled, notifications, commitment, locked, secure;
  final GroveState grove;
  int get trees => grove.trees;
  final Map<String, String> apps;
  final Set<String> selected, activeApps, blockedApps, completionApps;
  final Map<String, FocusAppBreak> appBreaks;
  static const breakOptions = [1, 3, 5, 10];

  static Map<String, FocusAppBreak> _parseBreaks(Map<Object?, Object?> data) {
    final raw = data['appBreaks'];
    if (raw is Map) {
      return {
        for (final entry in raw.entries)
          if (entry.key is String && entry.value is Map &&
              entry.value['until'] is int && entry.value['duration'] is int &&
              entry.value['duration'] > 0)
            entry.key as String: FocusAppBreak(
              until: entry.value['until'] as int,
              duration: entry.value['duration'] as int),
      };
    }
    // A live legacy global break is drawn on each existing pill.
    final pause = data['pause'] as int? ?? 0;
    return pause <= 0 ? {} : {
      for (final id in (data['selected'] as List).whereType<String>())
        id: FocusAppBreak(until: pause, duration: 300000),
    };
  }

  List<int> availableBreakMinutes(String id, int now) {
    if (locked || !activeApps.contains(id) || end <= now ||
        appBreaks[id]?.activeAt(now) == true) return const [];
    return breakOptions.where((minutes) => end - now > minutes * 60000).toList();
  }

  // All live breaks in a snapshot have already started. Growth resumes
  // after the latest one ends; the native checkpoint remains authoritative.
  int projectedGroveMs(int now) {
    if (!active || snapshotAt <= 0 || now <= snapshotAt) return grove.growthMs;
    final start = appBreaks.values.fold(snapshotAt, (at, rest) =>
      rest.until > at ? rest.until : at);
    final until = now < end ? now : end;
    return grove.growthMs + (until - start).clamp(0, sessionMs).toInt();
  }

  int get growthResumesAt => appBreaks.values.fold(snapshotAt, (at, rest) =>
    rest.until > at ? rest.until : at);

  int nextBoundary(int now) {
    if (!active) return next;
    return appBreaks.values.fold(end, (at, rest) =>
      rest.until > now && rest.until < at ? rest.until : at);
  }
  final int completionId, completionTrees;
  final int studyMs, sessionMs, snapshotAt;
  final int minutes, dailyMinutes, schedule, end, pause, next, attempts;

  bool get active => end > 0;
  bool get resting => pause > DateTime.now().millisecondsSinceEpoch;
  static const channel = MethodChannel('notesnav/focus');

  static Future<FocusSession> request(String action, {Set<String>? apps,
      int? minutes, int? schedule, bool? on, String? appId,
      int? breakMinutes, int? expectedEnd}) async {
    final request = channel.invokeMapMethod<Object?, Object?>(action, {
      'on': on, 'selected': apps?.toList(), 'duration': minutes, 'schedule': schedule,
      'appId': appId, 'breakMinutes': breakMinutes, 'expectedEnd': expectedEnd,
    });
    final data = await (action == 'start' || action == 'exit' || action == 'appExit'
        ? request : request.timeout(const Duration(seconds: 5)));
    return FocusSession(data!);
  }
}
