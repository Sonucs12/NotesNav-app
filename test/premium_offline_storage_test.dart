import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/services/offline_pdf_service.dart';
import 'package:notesnav_app/services/premium_pdf_cipher.dart';
import 'package:path/path.dart' as p;

void main() {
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
