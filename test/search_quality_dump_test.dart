import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/services/web_resource_search.dart';

const _queries = [
  'gate cse pdf', 'dbms notes', 'operating system pyq', 'beu mathematics 1 pyq',
  'coa', 'data structures book', 'rrb je previous year', 'ssc je electrical',
  'engineering mathematics bs grewal', 'java programming notes', 'isro scientist',
  'digital electronics syllabus', 'aktu 3rd semester', 'discrete mathematics',
  'computer networks pdf', 'theory of computation', 'compiler design notes',
  'ese civil', 'wilp bits', 'machine learning book pdf', 'python', 'c++ book',
  'drive google dbms', 'opeating system', 'data minning', 'algorithm cormen',
  'gate aptitude', 'electrical machine 2', 'official syllabus', 'semester 5 cse',
  'os', 'dsa', 'dbm', 'oper', 'network security', 'microprocessor 8085',
];

void main() {
  test('dump search results', () {
    final text = File('assets/education_search/index.json').readAsStringSync();
    final watch = Stopwatch()..start();
    final index = decodeWebIndex(text);
    final out = StringBuffer('index ${index.resources.length}\n');
    stdout.writeln('decode ${watch.elapsedMilliseconds} ms');
    var total = 0;
    for (final query in _queries) {
      for (final filter in [WebFilter.all, WebFilter.pdf]) {
        watch..reset()..start();
        final rows = index.search(query, filter);
        final micros = watch.elapsedMicroseconds;
        total += micros;
        out.writeln('## $query [${filter.name}] ${rows.length} results');
        for (final row in rows.take(5)) {
          out.writeln('  ${row.type} | ${row.title} | ${row.publisher}');
        }
        stdout.writeln('TIME ${filter.name} "$query": ${(micros / 1000).toStringAsFixed(1)} ms');
      }
    }
    stdout.writeln('TOTAL ${(total / 1000).toStringAsFixed(1)} ms');
    File(Platform.environment['DUMP_OUT'] ?? 'search_dump.txt').writeAsStringSync(out.toString());
  });
}
