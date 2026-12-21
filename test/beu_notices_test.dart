import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/notices/beu_notices.dart';

void main() {
  test('bundled notices have unique keys and newest dates first', () {
    final list = parseNotices(File('assets/beu/notices.json').readAsStringSync());
    expect(list.map((n) => n.key).toSet().length, list.length);
    expect(list.map((n) => n.source).toSet(), noticeSources.keys.toSet());
    for (final key in noticeSources.keys) {
      expect(list.where((n) => n.source == key).length, inInclusiveRange(1, 5));
    }
    for (var i = 1; i < list.length; i++) {
      expect(list[i].published.isAfter(list[i - 1].published), isFalse);
    }
  });

  test('legacy caches filter AKU and sort by date independently of corrections', () {
    final list = parseNotices(jsonEncode({'items': [
      for (var day = 1; day <= 8; day++) {
        'id': 'board-$day', 'date': '2026-01-0$day', 'revision': 'a',
        'url': 'https://beu-bih.ac.in/backend/$day.pdf',
        'title': day == 8 ? 'AKU results' : 'Exam $day', 'version': day == 4 ? 2 : 1,
      }
    ]}));
    expect(list.map((n) => n.id), ['board-7', 'board-6', 'board-5', 'board-4', 'board-3']);
    expect(latestVersion(list), 2);
  });

  test('a corrected PDF has its own unread key', () {
    final row = <String, dynamic>{
      'id': 'board-1', 'title': 'Exam timetable', 'date': '2026-12-20',
      'url': 'https://beu-bih.ac.in/backend/sample.PDF?view=1',
      'revision': 'one', 'version': 1,
    };
    final first = BeuNotice(row);
    expect(first.pdf, isTrue);
    expect(first.category, 'Exams');
    expect(BeuNotice({...row, 'revision': 'two'}).key, isNot(first.key));
    expect(() => BeuNotice({...row, 'url': 'https://beu-bih.ac.in.example.org/test.pdf'}),
        throwsFormatException);
    expect(() => parseNotices('{"items":[]}'), throwsFormatException);
  });
}
