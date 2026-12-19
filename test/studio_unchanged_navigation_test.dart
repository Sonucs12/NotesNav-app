import 'dart:async';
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
import 'package:notesnav_app/ui/widgets/app_action_row.dart';
import 'package:notesnav_app/ui/widgets/app_form_field.dart';

class _Temp implements Directory {
  @override
  Future<FileSystemEntity> delete({bool recursive = false}) async => this;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Engine implements PdfEngineBridge {
  int validations = 0, prompts = 0;
  Completer<void>? promptGate;
  StudioDraft? promptDraft;
  @override
  final progress = ValueNotifier<EngineProgress?>(null);
  @override
  Future<({Map<String, dynamic> data, Directory directory})> run(
      StudioMode mode, StudioDraft draft, String op, {bool mcp = false}) async {
    if (op == 'validate') validations++;
    if (op == 'prompt') {
      prompts++;
      promptDraft = draft;
      await promptGate?.future;
      return (data: {'text': 'Test prompt'}, directory: _Temp());
    }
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
  testWidgets('paste and prompt leave unrelated Studio widgets unchanged', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final engine = _Engine()..promptGate = Completer<void>();
    final storage = _Storage();
    final messenger = tester.binding.defaultBinaryMessenger;
    String? copied;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') return {'text': '{"sections":[]}'};
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(MaterialApp(home: PdfStudioScreen(storage: storage, engine: engine)));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    final fields = find.byType(AppFormField);
    await tester.enterText(find.descendant(of: fields.at(0), matching: find.byType(TextFormField)), 'AI');
    await tester.enterText(find.descendant(of: fields.at(1), matching: find.byType(TextFormField)), 'Unit 1');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    final details = tester.widget<AppFormField>(fields.first);
    final prompt = find.widgetWithText(AppActionRow, 'Copy prompt');
    final promptRow = tester.widget<AppActionRow>(prompt);
    final figure = find.widgetWithText(AppActionRow, 'Figures & Diagrams');
    final figureRow = tester.widget<AppActionRow>(figure);
    await tester.tap(find.byTooltip('Paste JSON'));
    await tester.pumpAndSettle();
    expect(tester.widget<StudioJsonPanel>(find.byType(StudioJsonPanel)).value, '{"sections":[]}');
    expect(tester.widget<Scaffold>(find.byType(Scaffold)), same(scaffold));
    expect(tester.widget<AppFormField>(fields.first), same(details));
    expect(tester.widget<AppActionRow>(prompt), same(promptRow));
    expect(tester.widget<AppActionRow>(figure), same(figureRow));
    final panel = tester.widget<StudioJsonPanel>(find.byType(StudioJsonPanel));
    await tester.tap(prompt);
    await tester.pumpAndSettle();
    expect(engine.prompts, 1);
    expect(engine.promptDraft!.form['subject'], 'AI');
    expect(engine.promptDraft!.json, isEmpty);
    expect(tester.widget<AppActionRow>(prompt), same(promptRow));
    expect(tester.widget<AppFormField>(fields.first), same(details));
    expect(tester.widget<StudioJsonPanel>(find.byType(StudioJsonPanel)), same(panel));
    engine.promptGate!.complete();
    await tester.pumpAndSettle();
    expect(copied, 'Test prompt');
    expect(tester.widget<Scaffold>(find.byType(Scaffold)), same(scaffold));
    expect(tester.widget<StudioJsonPanel>(find.byType(StudioJsonPanel)), same(panel));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });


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
