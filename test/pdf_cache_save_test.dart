import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/services/app_errors.dart';
import 'package:notesnav_app/services/offline_pdf_service.dart';
import 'package:path/path.dart' as p;

void main() {
  test('a completed free viewer cache saves locally with no download URL', () async {
    final root = await Directory.systemTemp.createTemp('pdf-cache-save-');
    addTearDown(() => root.delete(recursive: true));
    final service = OfflinePdfService(documents: () async => root, temporary: () async => root,
        checkNetwork: () async => false);
    const note = PdfNote(id: 'n1', title: 'Unit 1');
    final cache = await service.temporaryDirectory();
    final safeId = sha256.convert(utf8.encode(note.id)).toString();
    final file = File(p.join(cache.path, '$safeId.pdf'));
    final bytes = '%PDF-1.7\nCache copy'.codeUnits;
    await file.writeAsBytes(bytes);
    final pending = service.saveNoteOffline(note);
    expect(service.activeDownloads.value.single.id, note.id);
    final saved = await pending;
    expect(service.activeDownloads.value, isEmpty);
    expect(service.savedIds.value, contains(note.id));
    expect(service.savedRevision.value, 1);
    expect(await File(saved.filePath).readAsBytes(), bytes);
    expect(await file.exists(), isTrue);
    expect((await service.listOfflineNotes()).single.id, note.id);
    expect(OfflinePdfService.isDownloading(note.id), isFalse);
    await service.removeOfflineNote(note.id);
    expect(service.savedIds.value, isEmpty);
    expect(service.savedRevision.value, 2);
  });
  test('uncached offline save returns a network notice without an active download', () async {
    final root = await Directory.systemTemp.createTemp('pdf-offline-preflight-');
    addTearDown(() => root.delete(recursive: true));
    final service = OfflinePdfService(documents: () async => root, temporary: () async => root,
        checkNetwork: () async => false);
    const note = PdfNote(id: 'offline', title: 'Offline');
    await expectLater(service.saveNoteOffline(note),
        throwsA(predicate((Object e) => e is AppFailure && e.message == 'No internet connection.')));
    expect(service.activeDownloads.value, isEmpty);
    expect(OfflinePdfService.isDownloading(note.id), isFalse);
  });
}
