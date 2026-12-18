import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/core/utils/pdf_order.dart';
import 'package:notesnav_app/models/note_models.dart';

void main() {
  PdfNote note(String id, String title, String subject, {String semester = '5th semester',
      String university = 'BEU', bool pyq = false}) => PdfNote(
    id: id, title: title, subjectName: subject, semesterName: semester,
    universityId: university, isPyq: pyq,
  );

  test('groups subjects by first appearance and orders numerical units and parts', () {
    final input = [
      note('ai10', 'Artificial Intelligence Unit10', 'AI'),
      note('os2', 'Unit2 Operating Systems', 'OS'),
      note('ai2b', 'Artificial Intelligence Unit-2 Part II', 'AI'),
      note('ai1', 'Artificial Intelligence Unit 1 Introduction', 'AI'),
      note('ai4', 'Artificial Intelligence Unit IV', 'AI'),
      note('os1', 'Unit1 OS', 'OS'),
      note('ai2a', 'Artificial Intelligence Unit2 Part 1', 'AI'),
      note('aifull', 'AI Complete Notes', 'AI'),
    ];
    final original = input.map((n) => n.id).toList();
    expect(orderPdfNotes(input).map((n) => n.id),
      ['ai1','ai2a','ai2b','ai4','ai10','aifull','os1','os2']);
    expect(input.map((n) => n.id), original);
  });

  test('distinct title series stay contiguous inside one subject', () {
    final items = [
      note('ai3', 'AI Unit3', 'Artificial Intelligence'),
      note('full2b', 'Artificial Intelligence Unit 2 Part II', 'Artificial Intelligence'),
      note('os2', 'OS Unit2', 'Operating Systems'),
      note('ai1', 'ai UNIT-1 Introduction', 'Artificial Intelligence'),
      note('full1', 'Artificial Intelligence Unit1', 'Artificial Intelligence'),
      note('ai2', '  AI   Unit 2  ', 'Artificial Intelligence'),
      note('full2a', 'Artificial  Intelligence - Unit II Part 1', 'Artificial Intelligence'),
      note('full2dup', 'Artificial Intelligence Unit2 Part 1', 'Artificial Intelligence'),
      note('os1', 'OS Unit1', 'Operating Systems'),
      note('unknown2', 'Unit2', 'Artificial Intelligence'),
      note('unknown1', 'Unit1', 'Artificial Intelligence'),
      note('complete', 'AI Complete Notes', 'Artificial Intelligence'),
    ];
    expect(orderPdfNotes(items).map((n) => n.id), [
      'ai1','ai2','ai3','full1','full2a','full2dup','full2b',
      'unknown1','unknown2','complete','os1','os2',
    ]);
  });

  test('offline PDF adapter uses the same title-series order', () {
    OfflineNoteMeta saved(String id, String title) => OfflineNoteMeta(
      id: id, title: title, subjectName: 'Artificial Intelligence',
      semesterName: '5th Sem', isPremium: false, filePath: '/tmp/$id.pdf',
      sizeBytes: 1, savedAtIso: '', isPyq: false,
    );
    final items = [
      saved('a2', 'AI Unit2'),
      saved('b2', 'Artificial Intelligence Unit2'),
      saved('a1', 'AI Unit1'),
      saved('b1', 'Artificial Intelligence Unit1'),
    ];
    expect(orderStudyPdfs(items, keyOf: PdfOrderKey.fromOffline).map((n) => n.id),
      ['a1','a2','b1','b2']);
  });

  test('same subject in different universities and semesters does not mix', () {
    final items = [
      note('a2','Unit2','AI'),
      note('b2','Unit2','AI', university: 'SBTE'),
      note('c2','Unit2','AI', semester: '4th Sem'),
      note('a1','Unit1','AI', semester: '5th Sem'),
      note('b1','Unit1','AI', university: 'SBTE'),
      note('c1','Unit1','AI', semester: '4th semester'),
    ];
    expect(orderPdfNotes(items).map((n) => n.id), ['a1','a2','b1','b2','c1','c2']);
  });

  test('missing metadata uses explicit title prefix, never guesses unknown courses', () {
    final items = [
      const PdfNote(id:'a2', title:'Artificial Intelligence Unit2'),
      const PdfNote(id:'b1', title:'Unit1'),
      const PdfNote(id:'a1', title:'Artificial Intelligence Unit1'),
      const PdfNote(id:'b2', title:'Unit2'),
    ];
    expect(orderPdfNotes(items).map((n) => n.id), ['a1','a2','b1','b2']);
  });

  test('keeps PYQ ranking separate from notes and preserves unnumbered order', () {
    final items = [
      note('p1','2026 AI PYQ','AI',pyq:true),
      note('n2','Unit2','AI'),
      note('p2','2024 AI PYQ','AI',pyq:true),
      note('n1','Unit1','AI'),
      note('x','Complete','AI'),
      note('y','Revision','AI'),
    ];
    expect(orderPdfNotes(items).map((n) => n.id), ['p1','p2','n1','n2','x','y']);
  });
}
