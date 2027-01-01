import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/ui/screens/offline_screen.dart';

OfflineNoteMeta row(String id, String title, {String? name, String? subject, String? semester, bool paid = false}) =>
  OfflineNoteMeta(id: id, title: title, isPremium: paid, filePath: '/tmp/$id.pdf',
    sizeBytes: 1, savedAtIso: '', subjectName: name, subjectId: subject, semesterName: semester);

void main() {
  test('premium and free downloads merge regardless of download order', () {
    final rows = [
      row('2', 'Data Mining Unit2', subject: 'dm', paid: true),
      row('3', 'Data Mining Unit3', subject: 'different-branch', paid: true),
      row('1', 'Data Mining Unit1', name: 'Data Mining', subject: 'dm', semester: 'Semester 5'),
      row('4', 'Data Mining Unit4', name: 'data mining', semester: '5th sem', paid: true),
    ];
    final groups = groupOfflineSubjects(rows);
    expect(groups, hasLength(1));
    expect(groups.single.items.map((item) => item.id).toSet(), {'1', '2', '3', '4'});
    expect(groups.single.semester, '5th sem');
  });

  test('unknown subjects share one fallback and web files remain separate', () {
    final groups = groupOfflineSubjects([
      row('x', 'Unknown A', subject: 'x', paid: true),
      row('y', 'Unknown B', subject: 'y'),
      row('z', 'Unknown C', semester: '4th sem'),
      row('web-a', 'Web PDF'),
    ]);
    expect(groups, hasLength(1));
    expect(groups.single.subject, 'Other saved PDFs');
    expect(groups.single.items, hasLength(3));
  });

  test('ambiguous semester cannot merge using a title alone', () {
    final groups = groupOfflineSubjects([
      row('a', 'AI Unit1', name: 'AI', semester: '4th sem'),
      row('b', 'AI Unit1', name: 'AI', semester: '5th sem'),
      row('c', 'AI Unit2', paid: true),
    ]);
    expect(groups, hasLength(3));
    expect(groups.last.subject, 'Other saved PDFs');
    expect(groups.last.items.single.id, 'c');
  });
}
