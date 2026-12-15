import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/services/offline_pdf_service.dart';
import 'package:path/path.dart' as p;

void main() {
  test('offline files and temporary cache are isolated across account switches', () async {
    final root = await Directory.systemTemp.createTemp('offline-scope-');
    addTearDown(() => root.delete(recursive: true));
    OfflinePdfService scope(String? uid) => OfflinePdfService(
      userId: uid, documents: () async => root, temporary: () async => root,
    );
    final a = scope('alice');
    final b = scope('bob');
    final guest = scope(null);
    final folder = Directory(p.join(root.path, 'offline_notes', a.scope))..createSync(recursive: true);
    final file = File(p.join(folder.path, 'paid.pdf'))..writeAsStringSync('%PDF');
    final note = OfflineNoteMeta(id: 'paid', title: 'Paid notes', isPremium: true,
      filePath: file.path, sizeBytes: 4, savedAtIso: '');
    File(p.join(folder.path, 'index.json')).writeAsStringSync(jsonEncode([note.toJson()]));
    expect((await a.listOfflineNotes()).single.id, 'paid');
    expect(await b.listOfflineNotes(), isEmpty);
    expect(await guest.listOfflineNotes(), isEmpty);
    a.setEntitlements(const []);
    expect(await a.listOfflineNotes(), isEmpty);
    a.setEntitlements(const [PdfNote(id: 'paid', title: 'Paid notes', isPremium: true)]);
    expect(await a.getOfflineNote('paid'), isNotNull);
    final cache = await a.temporaryDirectory();
    File(p.join(cache.path, 'temp.pdf')).writeAsStringSync('%PDF');
    final otherCache = await b.temporaryDirectory();
    await a.deactivate();
    expect(await a.listOfflineNotes(), isEmpty);
    expect(cache.existsSync(), isFalse);
    expect(otherCache.existsSync(), isTrue);
    expect(file.existsSync(), isTrue);
    expect(await scope('alice').getOfflineNote('paid'), isNotNull);
  });
}
