import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/pdf_studio/models/studio_models.dart';
import 'package:notesnav_app/features/pdf_studio/services/studio_share.dart';

void main() {
  test('shared JSON picks the matching Studio mode', () {
    expect(studioModeOf('{"meta":{"unit":2},"sections":[{"heading":"A","blocks":[{"type":"paragraph","text":"x"}]}]}'),
      StudioMode.notes);
    expect(studioModeOf('{"meta":{"year":"BEU 2023"},"questions":[{"number":1,"question":"Q"}]}'),
      StudioMode.pyq);
    expect(studioModeOf('{"meta":{},"sections":[{"type":"unitdivider","label":"EXPERIMENT 1"}]}'),
      StudioMode.lab);
    expect(studioModeOf('{"meta":{},"sections":[{"blocks":[{"p":"Aim"}]}]}'), StudioMode.lab);
    // Notes for several units also contain unit dividers and must stay notes.
    expect(studioModeOf('{"meta":{},"sections":[{"type":"unitdivider","label":"Unit 1","title":"A"},{"heading":"H","blocks":[{"type":"paragraph","text":"x"}]}]}'), StudioMode.notes);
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
