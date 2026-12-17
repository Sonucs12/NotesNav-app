import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/pdf_studio/models/studio_models.dart';
import 'package:notesnav_app/features/pdf_studio/services/studio_sample.dart';
import 'package:notesnav_app/features/pdf_studio/services/studio_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('sample fills all fields for every mode', () {
    for (final mode in StudioMode.values) {
      final form = studioSampleForm((mode: mode, json: '{"meta":{}}'));
      for (final key in ['subject', 'branch', 'semester', mode.detailKey, mode.areaKey]) {
        expect(form[key], isNotEmpty);
      }
    }
    final form = studioSampleForm((mode: StudioMode.notes,
      json: '{"meta":{"subject":"Data Mining","unit":2,"topicsCovered":["Clustering","Classification"]}}'));
    expect(form['unit'], 'Unit 2');
    expect(form['syllabus'], '- Clustering\n- Classification');
  });

  test('regeneration replaces matching title or filename, preserves other modes and caches history', () async {
    final dir = await Directory.systemTemp.createTemp('studio-storage-test');
    addTearDown(() => dir.delete(recursive: true));
    final storage = StudioStorage('test', documents: () async => dir);
    final source = await File('${dir.path}/source.pdf').writeAsString('%PDF-first');
    final draft = StudioDraft(json: '{"meta":{"subject":"Data Mining","unit":1,"title":"Warehouse"}}');
    Future<StudioPdf> save(StudioStorage store, StudioMode mode, String name, StudioDraft data) =>
      store.savePdf(source: source, mode: mode, draft: data, fileName: name, pages: 1);
    final first = await save(storage, StudioMode.notes, 'Original.pdf', draft);
    final other = await save(storage, StudioMode.lab, 'Original.pdf', draft);
    await source.writeAsString('%PDF-updated');
    final replacement = await save(storage, StudioMode.notes, 'Renamed.pdf', draft);
    expect(await File(first.path).exists(), isFalse);
    expect(await File(replacement.path).readAsString(), '%PDF-updated');
    expect(await File(other.path).exists(), isTrue);
    final list = await storage.list();
    expect(list.map((e) => e.id), [replacement.id, other.id]);
    expect(identical(list, await storage.list()), isTrue);
    final reopened = StudioStorage('test', documents: () async => dir);
    expect((await reopened.list()).map((e) => e.id).toSet(), {replacement.id, other.id});
    final updated = await save(reopened, StudioMode.notes, 'Renamed.pdf',
      StudioDraft(json: '{"meta":{"subject":"Different"}}'));
    expect((await reopened.list()).map((e) => e.id).toSet(), {updated.id, other.id});
    await reopened.remove(updated);
    expect((await reopened.list()).single.id, other.id);
    expect(await StudioStorage('other', documents: () async => dir).list(), isEmpty);
  });
}
