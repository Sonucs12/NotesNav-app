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
      note('ai2b', 'AI Unit-2 Part II', 'AI'),
      note('ai1', 'Unit 1 Introduction', 'AI'),
      note('ai4', 'AI Unit IV', 'AI'),
      note('os1', 'Unit1 OS', 'OS'),
      note('ai2a', 'Unit2 Part 1', 'AI'),
      note('aifull', 'AI Complete Notes', 'AI'),
    ];
    final original = input.map((n) => n.id).toList();
    expect(orderPdfNotes(input).map((n) => n.id),
      ['ai1','ai2a','ai2b','ai4','ai10','aifull','os1','os2']);
    expect(input.map((n) => n.id), original);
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
