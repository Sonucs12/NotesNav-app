import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/notices/beu_notices.dart';

void main() {
  test('bundled notices have unique keys and newest feed version first', () {
    final list = parseNotices(File('assets/beu/notices.json').readAsStringSync());
    expect(list.map((n) => n.key).toSet().length, list.length);
    expect(list.every((n) => n.version <= list.first.version), isTrue);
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
