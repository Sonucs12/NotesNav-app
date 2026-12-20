import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/pdf_studio/models/studio_models.dart';
import 'package:notesnav_app/features/pdf_studio/screens/json_editor_screen.dart';

void main() {
  test('draft preserves JSON, options, figures and details', () {
    final draft = StudioDraft(form: {'subject': 'OS'}, json: '{"meta":{}}',
      images: {'figure.svg': '/private/figure.svg'}, supportPath: '/private/support.png');
    draft.options['fontSize'] = 14;
    final restored = StudioDraft.fromJson(draft.toJson());
    expect(restored.form['subject'], 'OS');
    expect(restored.json, draft.json);
    expect(restored.images, draft.images);
    expect(restored.supportPath, draft.supportPath);
    expect(restored.options['fontSize'], 14);
    expect(restored.options['boxDefinition'], true);
  });

  test('Patrick Hand defaults and explicit font choices are preserved', () {
    expect(StudioDraft().fontFamily, 'Patrick Hand');
    expect(StudioDraft.fromJson({}).fontFamily, 'Patrick Hand');
    for (final family in StudioDraft.fontFamilies) {
      final draft = StudioDraft(options: {'fontFamily': family});
      expect(StudioDraft.fromJson(draft.toJson()).fontFamily, family);
    }
    expect(StudioDraft(options: {'fontFamily': 'invalid'}).fontFamily, 'Patrick Hand');
  });

  test('page colors persist across draft reload and default to white', () {
    expect(StudioDraft().paperColor, 'white');
    expect(StudioDraft.fromJson({}).paperColor, 'white');
    for (final paper in StudioDraft.paperColors) {
      final draft = StudioDraft(options: {'paper': paper});
      expect(StudioDraft.fromJson(draft.toJson()).paperColor, paper);
    }
    expect(StudioDraft(options: {'paper': 'invalid'}).paperColor, 'white');
  });

  test('SVG background removal defaults on and persists explicit opt-out', () {
    expect(StudioDraft().options['removeSvgBackground'], true);
    expect(StudioDraft.fromJson({}).options['removeSvgBackground'], true);
    final draft = StudioDraft(options: {'removeSvgBackground': false});
    expect(StudioDraft.fromJson(draft.toJson()).options['removeSvgBackground'], false);
  });

  test('legacy compression overrides are discarded', () {
    final restored = StudioDraft.fromJson({'options': {'compress': false, 'fontSize': 14}});
    expect(restored.options.containsKey('compress'), isFalse);
    expect(restored.options['fontSize'], 14);
    expect(StudioDraft.defaultOptions.containsKey('compress'), isFalse);
  });

  test('JSON formatting preserves document contents', () {
    expect(prettyJson('{"sections":[]}'), '{\n  "sections": []\n}');
  });
}
