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

  test('JSON formatting preserves document contents', () {
    expect(prettyJson('{"sections":[]}'), '{\n  "sections": []\n}');
  });
}
