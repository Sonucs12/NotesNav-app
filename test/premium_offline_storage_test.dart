import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/services/offline_pdf_service.dart';
import 'package:notesnav_app/services/premium_pdf_cipher.dart';
import 'package:path/path.dart' as p;

void main() {
  test('free to premium removes saved and cached plaintext, blocks stale access and preserves unrelated files', () async {
    final root = await Directory.systemTemp.createTemp('offline-revoke-');
    addTearDown(() => root.delete(recursive: true));
    final service = OfflinePdfService(userId: 'alice', documents: () async => root,
      temporary: () async => root, checkNetwork: () async => false);
    const free = PdfNote(id: 'a', title: 'Notes');
    const premium = PdfNote(id: 'a', title: 'Notes', isPremium: true);
    final dir = await Directory(p.join(root.path, 'offline_notes', service.scope)).create(recursive: true);
    final cache = await service.temporaryDirectory();
    final rows = <OfflineNoteMeta>[];
    final cached = <String, File>{};
    for (final id in ['a', 'b']) {
      final file = await File(p.join(dir.path, '$id.pdf')).writeAsString('%PDF-1.7');
      rows.add(OfflineNoteMeta(id: id, title: id, isPremium: false,
        filePath: file.path, sizeBytes: 8, savedAtIso: ''));
      final hash = sha256.convert(utf8.encode(id)).toString();
      cached[id] = await File(p.join(cache.path, '$hash.pdf')).writeAsString('%PDF-1.7');
    }
    await File(p.join(dir.path, 'index.json')).writeAsString(jsonEncode(rows.map((e) => e.toJson()).toList()));
    expect(await service.listOfflineNotes(), hasLength(2));
    expect(service.canUseNote(free), isTrue);
    service.setEntitlements([]);
    final task = service.updateOfflineMetadata({'a': premium});
    expect(service.canUseNote(free), isFalse);
    expect(service.canUseNote(premium), isFalse);
    await task;
    expect(await service.getOfflineNote('a'), isNull);
    expect(File(rows.first.filePath).existsSync(), isFalse);
    expect(cached['a']!.existsSync(), isFalse);
    expect(cached['b']!.existsSync(), isTrue);
    expect(File(rows.last.filePath).existsSync(), isTrue);
    expect(service.savedIds.value, {'b'});
    await expectLater(service.saveNoteOffline(free), throwsA(anything));
    await expectLater(service.resolveDownloadUrl(free), throwsA(anything));
    final revision = service.savedRevision.value;
    await service.updateOfflineMetadata({'a': premium});
    expect(service.savedRevision.value, revision);
    service.setEntitlements([premium]);
    expect(service.canUseNote(premium), isTrue);
    expect(service.canUseNote(free), isFalse);
    await service.updateOfflineMetadata({'a': free});
    expect(service.canUseNote(free), isTrue);
  });

  test('reuse the offline index and serialize metadata edits with deletion', () async {
    final root = await Directory.systemTemp.createTemp('offline-index-');
    addTearDown(() => root.delete(recursive: true));
    final service = OfflinePdfService(userId: 'alice', documents: () async => root);
    final dir = await Directory(p.join(root.path, 'offline_notes', service.scope)).create(recursive: true);
    final rows = <OfflineNoteMeta>[];
    for (final id in ['a', 'b']) {
      final file = await File(p.join(dir.path, '$id.pdf')).writeAsString('%PDF');
      rows.add(OfflineNoteMeta(id: id, title: id, isPremium: false,
        filePath: file.path, sizeBytes: 4, savedAtIso: ''));
    }
    await File(p.join(dir.path, 'index.json')).writeAsString(jsonEncode(rows.map((e) => e.toJson()).toList()));
    final first = await service.listOfflineNotes();
    expect(first, hasLength(2));
    expect(identical(first, await service.listOfflineNotes()), isTrue);
    await Future.wait([
      service.removeOfflineNote('a'),
      service.updateOfflineMetadata(const {'b': PdfNote(id: 'b', title: 'b', subjectName: 'AI')}),
    ]);
    expect((await service.listOfflineNotes()).single.id, 'b');
    await File(rows.last.filePath).delete();
    expect(await service.getOfflineNote('b'), isNull);
    expect(await service.listOfflineNotes(), isEmpty);
  });

  test('premium metadata hides delivery links and network access uses verifier', () async {
    const note = PdfNote(id: 'p', title: 'Paid', isPremium: true,
      driveUrl: 'https://example.invalid/private', cloudinaryUrl: 'https://example.invalid/paid.pdf',
      filePath: 'private.pdf');
    expect(note.withoutPremiumDelivery().resolvedPdfUrl, isNull);
    var calls = 0;
    final service = OfflinePdfService(userId: 'alice', authorizePremium: (n) async {
      calls++;
      expect(n.id, 'p');
      return 'https://example.invalid/authorized.pdf';
    });
    expect(await service.resolveDownloadUrl(note), 'https://example.invalid/authorized.pdf');
    expect(calls, 1);
    final guest = OfflinePdfService(authorizePremium: (_) async {
      fail('guest should not request premium access');
    });
    await expectLater(guest.resolveDownloadUrl(note), throwsA(anything));
  });

  test('save premium from viewer memory, reopen offline and migrate owned legacy PDF', () async {
    final root = await Directory.systemTemp.createTemp('premium-offline-');
    addTearDown(() => root.delete(recursive: true));
    final keys = <String, String>{};
    final cipher = PremiumPdfCipher(
      readKey: (key) async => keys[key],
      writeKey: (key, value) async { keys[key] = value; },
    );
    OfflinePdfService account(String? uid) => OfflinePdfService(
      userId: uid, documents: () async => root, temporary: () async => root,
      cipher: cipher,
    );
    const note = PdfNote(id: 'p1', title: 'Premium', isPremium: true);
    final bytes = Uint8List.fromList('%PDF-1.7\nprivate'.codeUnits);
    final a = account('alice');
    await expectLater(a.saveNoteOffline(note, premiumBytes: bytes), throwsA(anything));
    a.setEntitlements([note]);
    final saved = await a.saveNoteOffline(note, premiumBytes: bytes);
    final file = File(saved.filePath);
    expect(file.path.endsWith('.npdf'), isTrue);
    expect(PremiumPdfCipher.isEncrypted(file.readAsBytesSync()), isTrue);
    expect(await a.readPremiumFile(file, note.id, migrateLegacy: true), bytes);
    final b = account('bob');
    expect(await b.listOfflineNotes(), isEmpty);
    await expectLater(b.readPremiumFile(file, note.id, migrateLegacy: true), throwsA(anything));
    final guest = account(null);
    await expectLater(guest.readPremiumFile(file, note.id, migrateLegacy: true), throwsA(anything));
    await a.deactivate();
    expect(file.existsSync(), isTrue);
    final reopened = account('alice');
    expect(await reopened.readPremiumFile(file, note.id, migrateLegacy: true), bytes);

    final legacy = File(p.join(file.parent.path, 'legacy.pdf'))..writeAsBytesSync(bytes);
    final old = OfflineNoteMeta(id: 'old', title: 'Old', isPremium: true,
      filePath: legacy.path, sizeBytes: bytes.length, savedAtIso: '');
    File(p.join(file.parent.path, 'index.json')).writeAsStringSync(
      jsonEncode([saved.toJson(), old.toJson()]),
    );
    expect(await reopened.readPremiumFile(legacy, old.id, migrateLegacy: true), bytes);
    expect(PremiumPdfCipher.isEncrypted(legacy.readAsBytesSync()), isTrue);
    await reopened.removeOfflineNote(old.id);
    expect(legacy.existsSync(), isFalse);
    expect(file.existsSync(), isTrue);
  });
}
