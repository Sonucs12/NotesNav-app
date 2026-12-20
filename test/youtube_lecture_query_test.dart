import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/core/utils/youtube_lecture_query.dart';

void main() {
  String? query({String title = '', String? subject, bool isPyq = false, bool fullCourse = false}) =>
    youtubeLectureUrl(title: title, subject: subject, isPyq: isPyq, fullCourse: fullCourse)?.queryParameters['search_query'];

  test('uses subject, normalized unit number and actual topic without repetition', () {
    expect(query(subject: 'Artificial Intelligence', title: 'AI Unit2 - Problem Solving and Search.pdf'),
      'Artificial Intelligence Unit 2 Problem Solving and Search lectures');
    expect(query(subject: 'Data Mining', title: 'Data Mining Unit III - Classification Notes (2).pdf'),
      'Data Mining Unit 3 Classification lectures');
    expect(query(subject: 'Artificial Neural Networks', title: 'ANN Unit1.pdf'),
      'Artificial Neural Networks Unit 1 lectures');
  });

  test('does not invent missing topic or use generic web metadata', () {
    expect(query(subject: 'Web resources', title: 'Computer Networks Unit 4 - Routing.pdf'),
      'Computer Networks Unit 4 Routing lectures');
    expect(query(subject: 'Data Mining', title: 'Unit 2'), 'Data Mining Unit 2 lectures');
    expect(query(title: 'Untitled PDF'), isNull);
    expect(query(title: 'Unit 3.pdf'), isNull);
  });

  test('subject header, PYQ and URL encoding', () {
    expect(query(subject: 'Linear Algebra & Optimization', fullCourse: true),
      'Linear Algebra & Optimization full course playlist');
    expect(query(subject: 'DBMS', title: 'DBMS 2024 PYQ.pdf', isPyq: true),
      'DBMS 2024 PYQ question paper solutions');
    final uri = youtubeLectureUrl(subject: 'C++', fullCourse: true)!;
    expect(uri.host, 'www.youtube.com');
    expect(uri.path, '/results');
    expect(uri.queryParameters['search_query'], 'C++ full course playlist');
  });
}
