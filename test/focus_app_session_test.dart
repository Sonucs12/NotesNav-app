import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/focus/focus_session.dart';

FocusSession snapshot({int end = 1000000, bool locked = false,
    List<String> active = const ['a', 'b'], Map<String, Object> breaks = const {}}) =>
    FocusSession({
      'apps': {'a': 'App A', 'b': 'App B'}, 'selected': ['a', 'b'],
      'activeApps': active, 'appBreaks': breaks, 'enabled': true, 'locked': locked,
      'duration': 25, 'dailyMinutes': 25, 'schedule': -1, 'end': end,
      'pause': 0, 'next': 0, 'attempts': 0,
    });

void main() {
  test('only breaks shorter than remaining focus time are offered', () {
    final session = snapshot();
    expect(session.availableBreakMinutes('a', 700000), [2]);
    expect(session.availableBreakMinutes('a', 940000), isEmpty);
    expect(session.availableBreakMinutes('a', 880000), isEmpty);
    expect(session.availableBreakMinutes('a', 879999), [2]);
    expect(snapshot(locked: true).availableBreakMinutes('a', 0), isEmpty);
    expect(snapshot(active: ['a']).availableBreakMinutes('b', 0), isEmpty);
  });

  test('break progress shrinks and expiration returns the app to focus', () {
    final session = snapshot(breaks: {
      'a': {'until': 500000, 'duration': 300000},
      'b': {'until': 800000, 'duration': 180000},
    });
    final rest = session.appBreaks['a']!;
    expect(rest.fractionLeft(200000), 1);
    expect(rest.fractionLeft(350000), .5);
    expect(rest.secondsLeft(499999), 1);
    expect(rest.secondsLeft(500000), 0);
    expect(rest.fractionLeft(500000), 0);
    expect(session.availableBreakMinutes('a', 350000), isEmpty);
    expect(session.availableBreakMinutes('a', 500000), [2]);
    expect(session.nextBoundary(350000), 500000);
    expect(session.nextBoundary(500000), 800000);
    expect(session.nextBoundary(800000), session.end);
  });

  test('session app exit does not change saved configuration', () {
    final session = snapshot(active: ['a']);
    expect(session.selected, {'a', 'b'});
    expect(session.activeApps, {'a'});
  });
}
