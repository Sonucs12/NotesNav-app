import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/pdf_studio/services/studio_files.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = StudioFiles.channel;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('JSON import requests one native document', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'pick');
      expect(call.arguments, {'kind': 'json', 'multiple': false});
      return [{'name': 'notes.json', 'path': '/cache/studio_imports/id/import.json'}];
    });
    final files = await StudioFiles.pick(images: false, multiple: true);
    expect(files.single.name, 'notes.json');
    expect(files.single.path, endsWith('import.json'));
  });

  test('image picker supports multiple and cancellation', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'pick');
      expect(call.arguments, {'kind': 'images', 'multiple': true});
      return [];
    });
    expect(await StudioFiles.pick(images: true, multiple: true), isEmpty);
  });

  test('export streams the native file path and handles cancel', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'exportPdf');
      expect(call.arguments, {'path': '/private/test.pdf', 'name': 'test.pdf'});
      return false;
    });
    expect(await StudioFiles.exportPdf('/private/test.pdf', 'test.pdf'), isFalse);
  });

  test('multi-share sends selected local PDF paths', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'sharePdfs');
      expect(call.arguments, {'paths': ['/private/a.pdf', '/private/b.pdf']});
      return null;
    });
    await StudioFiles.sharePdfs(['/private/a.pdf', '/private/b.pdf']);
  });

  test('share passes only the generated file path', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'sharePdf');
      expect(call.arguments, {'path': '/private/test.pdf'});
      return null;
    });
    await StudioFiles.sharePdf('/private/test.pdf');
  });
}
