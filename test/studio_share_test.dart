import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/pdf_studio/models/studio_models.dart';
import 'package:notesnav_app/features/pdf_studio/services/studio_share.dart';

void main() {
  test('Markdown shares accept metadata, equations and plain .md files', () async {
    expect(studioModeOf('---\nsubject: Mathematics\n---\n# Vectors'), StudioMode.notes);
    expect(studioModeOf(r'$$x^2$$'), StudioMode.notes);
    const file = SharedStudioJson(name: 'UNIT.MD', text: 'Linear algebra');
    expect(await file.detectMode(), StudioMode.notes);
    const invalid = SharedStudioJson(name: 'bad.json', text: '{"other":1}');
    expect(await invalid.detectMode(), isNull);
  });

  test('shared JSON picks the matching Studio mode', () {
    expect(studioModeOf('{"meta":{"unit":2},"sections":[{"heading":"A","blocks":[{"type":"paragraph","text":"x"}]}]}'),
      StudioMode.notes);
    expect(studioModeOf('{"meta":{"year":"BEU 2023"},"questions":[{"number":1,"question":"Q"}]}'),
      StudioMode.pyq);
    expect(studioModeOf('{"meta":{},"sections":[{"type":"unitdivider","label":"EXPERIMENT 1"}]}'),
      StudioMode.lab);
    expect(studioModeOf('{"meta":{},"sections":[{"blocks":[{"p":"Aim"}]}]}'), StudioMode.notes);
    // Notes for several units also contain unit dividers and must stay notes.
    expect(studioModeOf('{"meta":{},"sections":[{"type":"unitdivider","label":"Unit 1","title":"A"},{"heading":"H","blocks":[{"type":"paragraph","text":"x"}]}]}'), StudioMode.notes);
  });

  test('compact notes and nested unit dividers stay in Notes', () {
    expect(studioModeOf('{"meta":{"unit":"All Units"},"sections":[{"blocks":[{"type":"unitdivider","label":"Unit 1"},{"h2":"Introduction"},{"p":"Theory"}]}]}'), StudioMode.notes);
    expect(studioModeOf('{"meta":{},"sections":[{"blocks":[{"h2":"Introduction"},{"p":"Explanation"}]}]}'), StudioMode.notes);
    expect(studioModeOf('{"meta":{"unit":2},"sections":[{"blocks":[{"h2":"Aim"},{"h2":"Procedure"},{"h2":"Conclusion"}]}]}'), StudioMode.notes);
    expect(studioModeOf('{"meta":{},"sections":[{"type":"unitdivider","label":"Labelling techniques"}]}'), StudioMode.notes);
  });

  test('real experiment dividers and lab document structure select Lab Manual', () {
    expect(studioModeOf('{"meta":{},"sections":[{"blocks":[{"type":"unitdivider","label":"Experiment 2"},{"h2":"Aim"}]}]}'), StudioMode.lab);
    expect(studioModeOf('{"meta":{"subject":"DBMS Lab"},"sections":[{"blocks":[{"p":"Aim"}]}]}'), StudioMode.lab);
    expect(studioModeOf('{"meta":{},"sections":[{"blocks":[{"h2":"Aim"},{"h2":"Procedure"},{"h2":"Observation / Result"}]}]}'), StudioMode.lab);
  });

  test('shared JSON code fences and BOM are accepted', () {
    expect(studioModeOf('\uFEFF\x60\x60\x60json\n{"meta":{"unit":1},"sections":[{"blocks":[{"p":"Notes"}]}]}\n\x60\x60\x60'), StudioMode.notes);
  });

  test('shared JSON that is not a NotesNav file has no mode', () {
    expect(studioModeOf('not json'), isNull);
    expect(studioModeOf('[1,2,3]'), isNull);
    expect(studioModeOf('{"hello":"world"}'), isNull);
  });

  test('large shared JSON is detected off the main isolate', () async {
    final big = '{"meta":{},"questions":[${List.filled(8000, '{"number":1,"question":"Q"}').join(',')}]}';
    expect(big.length, greaterThan(200000));
    expect(await detectStudioMode(big), StudioMode.pyq);
  });
}
