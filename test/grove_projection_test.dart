import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/focus/focus_session.dart';

void main() {
  FocusSession session({Map<String, Object> breaks = const {}, int end = 1000000}) =>
    FocusSession({
      'apps': {'a': 'App A', 'b': 'App B'}, 'selected': ['a', 'b'],
      'enabled': true, 'duration': 25, 'dailyMinutes': 25,
      'schedule': -1, 'end': end, 'pause': 0, 'next': 0, 'attempts': 0,
      'growthMs': 120000, 'snapshotAt': 100000, 'appBreaks': breaks,
    });

  test('local presentation only credits future eligible time until the deadline', () {
    final value = session();
    expect(value.projectedGroveMs(90000), 120000);
    expect(value.projectedGroveMs(160000), 180000);
    expect(value.projectedGroveMs(2000000), 1020000);
    expect(session(end: 0).projectedGroveMs(160000), 120000);
    expect(value.grove.growthMs, 120000);
  });

  test('overlapping active breaks pause projection until the last break expires', () {
    final value = session(breaks: {
      'a': {'until': 220000, 'duration': 180000},
      'b': {'until': 400000, 'duration': 300000},
    });
    expect(value.growthResumesAt, 400000);
    expect(value.projectedGroveMs(220000), 120000);
    expect(value.projectedGroveMs(400000), 120000);
    expect(value.projectedGroveMs(460000), 180000);
  });
}
