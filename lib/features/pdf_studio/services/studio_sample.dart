import 'dart:convert';
import '../models/studio_models.dart';

/// Mirrors NotesHunt's buildSample defaults and fills every input.
Map<String, String> studioSampleForm(({StudioMode mode, String json}) input) {
  final root = jsonDecode(input.json) as Map;
  final meta = (root['meta'] as Map?) ?? {};
  String read(String key, String fallback) {
    final value = meta[key]?.toString().trim() ?? '';
    return value.isEmpty ? fallback : value;
  }
  final mode = input.mode;
  final form = <String, String>{
    'subject': read('subject', switch (mode) {
      StudioMode.notes => 'Engineering Chemistry',
      StudioMode.pyq => 'Operating Systems',
      StudioMode.lab => 'Database Management System Lab',
    }),
    'branch': read('branch', 'Computer Science & Engineering'),
    'semester': read('semester', mode == StudioMode.notes ? '1st Semester' : '4th Semester'),
  };
  switch (mode) {
    case StudioMode.notes:
      final unit = read('unit', '4');
      form['unit'] = unit.toLowerCase().startsWith('unit') ? unit : 'Unit $unit';
      final topics = meta['topicsCovered'];
      form['syllabus'] = topics is List && topics.isNotEmpty
          ? topics.map((e) => '- $e').join('\n') : read('title', 'Engineering Chemistry');
      break;
    case StudioMode.pyq:
      form['year'] = read('year', 'BEU 2023');
      form['questions'] = '1. Explain process scheduling algorithms with Gantt charts.\n2. What is deadlock? Discuss Coffman conditions.\n3. Differentiate between paging and segmentation with examples.\n4. Design a DFA for binary strings ending in 01.\n5. Construct an NFA accepting strings with substring ab.';
      break;
    case StudioMode.lab:
      form['labName'] = read('title', 'DBMS Lab Manual (Experiments 1 to 3)');
      form['experiments'] = 'Experiment 1: Decide on a case study and write the problem statement.\nExperiment 2: Draw the ER diagram. Identify entities, attributes, relationships, cardinalities.\nExperiment 3: Creation of Tables using SQL with primary and foreign keys.';
      break;
  }
  return form;
}
