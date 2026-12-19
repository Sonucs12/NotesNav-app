import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/pdf_studio/models/studio_models.dart';
import 'package:notesnav_app/features/pdf_studio/screens/pdf_studio_screen.dart';
import 'package:notesnav_app/features/pdf_studio/widgets/studio_generation_card.dart';
import 'package:notesnav_app/features/pdf_studio/widgets/studio_json_panel.dart';
import 'package:notesnav_app/features/pdf_studio/widgets/studio_code_field.dart';
import 'package:notesnav_app/features/pdf_studio/services/pdf_engine_bridge.dart';
import 'package:notesnav_app/features/pdf_studio/services/studio_files.dart';
import 'package:notesnav_app/features/pdf_studio/services/studio_storage.dart';

class _Temp implements Directory {
  @override
  Future<FileSystemEntity> delete({bool recursive = false}) async => this;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Engine implements PdfEngineBridge {
  int validations = 0;
  @override
  final progress = ValueNotifier<EngineProgress?>(null);
  @override
  Future<({Map<String, dynamic> data, Directory directory})> run(
      StudioMode mode, StudioDraft draft, String op, {bool mcp = false}) async {
    if (op == 'validate') validations++;
    return (data: {'ok': true, 'errors': [], 'warnings': []}, directory: _Temp());
  }
  @override
  Future<String?> pasteImage() async => null;
  @override
  void dispose() => progress.dispose();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Storage implements StudioStorage {
  int loads = 0, saves = 0;
  @override
  Future<Map<StudioMode, StudioDraft>> loadDrafts() async {
    loads++;
    return {StudioMode.notes: StudioDraft(json: '{"sections":[{"heading":"Topic","blocks":[{"type":"image","caption":"Figure","src":""}]}]}')};
  }
  @override
  Future<void> saveDrafts(Map<StudioMode, StudioDraft> drafts) async { saves++; }
  @override
  Future<List<StudioPdf>> list() async => [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('JSON validation updates status without rebuilding the editor or page', (tester) async {
    final engine = _Engine();
    final storage = _Storage();
    await tester.pumpWidget(MaterialApp(home: PdfStudioScreen(storage: storage, engine: engine)));
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(find.byType(StudioJsonPanel),
      find.byType(ListView).first, const Offset(0, -250));
    await tester.pumpAndSettle();
    final panel = tester.widget<StudioJsonPanel>(find.byType(StudioJsonPanel));
    final page = tester.widget<Scaffold>(find.byType(Scaffold));
    final editor = find.descendant(of: find.byType(StudioCodeField), matching: find.byType(TextField));
    await tester.enterText(editor, '{"sections":[]}');
    await tester.pump();
    expect(tester.widget<StudioJsonPanel>(find.byType(StudioJsonPanel)), same(panel));
    expect(tester.widget<Scaffold>(find.byType(Scaffold)), same(page));
    await tester.pump(const Duration(milliseconds: 360));
    await tester.pump(const Duration(milliseconds: 510));
    await tester.pumpAndSettle();
    expect(tester.widget<StudioJsonPanel>(find.byType(StudioJsonPanel)), same(panel));
    expect(tester.widget<Scaffold>(find.byType(Scaffold)), same(page));
    expect(tester.widget<StudioGenerationCard>(find.byType(StudioGenerationCard)).valid, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('returning without editing reuses validation and cancelling image picker keeps draft',
      (tester) async {
    final engine = _Engine();
    final storage = _Storage();
    final messenger = tester.binding.defaultBinaryMessenger;
    var picks = 0;
    messenger.setMockMethodCallHandler(StudioFiles.channel, (MethodCall call) async {
      if (call.method == 'pick') { picks++; return []; }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(StudioFiles.channel, null));
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(MaterialApp(home: PdfStudioScreen(storage: storage, engine: engine)));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(engine.validations, 1);
    expect(storage.loads, 1);
    await tester.tap(find.byTooltip('Saved PDFs'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(engine.validations, 1);

    final figures = find.text('Figures & Diagrams');
    await tester.dragUntilVisible(figures, find.byType(ListView).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.text('Upload images'), findsNothing);
    await tester.tap(figures);
    await tester.pumpAndSettle();
    final paste = find.text('Paste');
    final support = find.text('Support page image');
    final before = tester.getTopLeft(support);
    await tester.tap(paste);
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(tester.getTopLeft(support), before);
    await tester.pumpAndSettle();
    final upload = find.text('Upload images');
    await tester.dragUntilVisible(upload, find.byType(ListView).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.ensureVisible(upload);
    await tester.tap(upload);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Upload images'), findsNothing);
    expect(picks, 1);
    expect(engine.validations, 1);
    expect(storage.loads, 1);
    expect(storage.saves, 0);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
