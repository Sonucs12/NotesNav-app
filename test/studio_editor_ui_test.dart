import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:notesnav_app/ui/widgets/app_icons.dart';
import 'package:notesnav_app/ui/widgets/ui_spacing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/pdf_studio/models/studio_models.dart';
import 'package:notesnav_app/features/pdf_studio/screens/json_editor_screen.dart';
import 'package:notesnav_app/features/pdf_studio/widgets/studio_figure_assets.dart';
import 'package:notesnav_app/features/pdf_studio/widgets/studio_json_panel.dart';
import 'package:notesnav_app/ui/widgets/app_form_field.dart';
import 'package:notesnav_app/features/pdf_studio/widgets/studio_generation_card.dart';
import 'package:notesnav_app/features/pdf_studio/services/pdf_engine_bridge.dart';
import 'package:notesnav_app/features/pdf_studio/services/studio_storage.dart';
import 'package:notesnav_app/features/pdf_studio/screens/studio_images_screen.dart';
import 'package:notesnav_app/features/pdf_studio/services/studio_clipboard.dart';
import 'package:notesnav_app/ui/widgets/section_card.dart';
import 'package:notesnav_app/features/pdf_studio/widgets/studio_code_field.dart';
import 'package:notesnav_app/features/pdf_studio/widgets/studio_json_preview.dart';

void main() {
  testWidgets('JSON paste and editor panel paint shared border above content', (tester) async {
    for (final brightness in Brightness.values) {
      for (final value in ['', '{}']) {
        final theme = ThemeData(brightness: brightness);
        await tester.pumpWidget(MaterialApp(theme: theme, home: Scaffold(body:
          StudioJsonPanel(key: ValueKey(value), value: value, busy: false, onChanged: (_) {},
            onPaste: () {}, onImport: () {}, onSample: () {}, onPrompt: () {},
            onBlocks: () {}, onExpand: () {}),
        )));
        final panel = find.byType(StudioJsonPanel);
        final border = tester.widget<DecoratedBox>(find.descendant(of: panel,
          matching: find.byWidgetPredicate((widget) => widget is DecoratedBox &&
            widget.position == DecorationPosition.foreground &&
            widget.decoration is BoxDecoration &&
            (widget.decoration as BoxDecoration).border != null)).first);
        final colors = Theme.of(tester.element(panel)).colorScheme;
        expect((border.decoration as BoxDecoration).border,
          Border.fromBorderSide(UiSpacing.controlBorder(colors)));
      }
    }
  });

  test('large JSON preview bounds long lines without changing source', () {
    final source = 'header\n${List.filled(10000, 'x').join()}\nfooter';
    final lines = studioPreviewLines(source);
    expect(lines.length, 3);
    expect(lines[1].length, 501);
    expect(lines[2], 'footer');
    expect(source.length, greaterThan(10000));
  });

  testWidgets('native editor scrolls independently and shares its controller with visible scrollbar', (tester) async {
    final text = TextEditingController(text: List.generate(100, (i) => 'Line $i').join('\n'));
    addTearDown(text.dispose);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SizedBox(height: 180,
      child: StudioCodeField(controller: text, decoration: const InputDecoration()),
    ))));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byType(TextField));
    final bar = tester.widget<Scrollbar>(find.byType(Scrollbar));
    expect(bar.thumbVisibility, isTrue);
    expect(bar.controller, same(field.scrollController));
    expect(field.scrollController!.position.maxScrollExtent, greaterThan(0));
    field.scrollController!.jumpTo(100);
    await tester.pumpAndSettle();
    expect(field.scrollController!.offset, 100);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('non-generation work does not display a global progress bar', (tester) async {
    final progress = ValueNotifier<EngineProgress?>(null);
    addTearDown(progress.dispose);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StudioGenerationCard(
      output: null, stale: false, busy: true, generating: false, progress: progress,
      hasJson: true, valid: true, invalid: false, onGenerate: () {},
    ))));
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('Generate PDF'), findsOneWidget);
  });

  testWidgets('saved PDF footer switches between Preview and Regenerate, retaining icon download', (tester) async {
    final progress = ValueNotifier<EngineProgress?>(null);
    addTearDown(progress.dispose);
    final pdf = StudioPdf(id: '1-1', mode: StudioMode.notes, fileName: 'Notes.pdf',
      path: '/test/Notes.pdf', pages: 2, size: 100, json: '{}',
      createdAt: 1, draft: StudioDraft());
    var generates = 0;
    Widget view({required bool stale, bool valid = true, bool generating = false}) =>
      MaterialApp(home: Scaffold(body: StudioGenerationCard(
        output: pdf, stale: stale, busy: generating, generating: generating,
        progress: progress, hasJson: true, valid: valid, invalid: false,
        onGenerate: () => generates++, onPreview: (_) {},
      )));
    await tester.pumpWidget(view(stale: false));
    expect(find.text('Preview'), findsOneWidget);
    expect(find.text('Regenerate'), findsNothing);
    expect(find.text('Download'), findsNothing);
    expect(find.byTooltip('Download'), findsOneWidget);
    expect(find.descendant(of: find.byTooltip('Download'), matching: find.byIcon(AppIcons.download)), findsOneWidget);
    await tester.pumpWidget(view(stale: true, valid: false));
    expect(find.text('Content modified · Click Regenerate'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Regenerate')).onPressed, isNull);
    await tester.pumpWidget(view(stale: true));
    await tester.tap(find.text('Regenerate'));
    expect(generates, 1);
    progress.value = (step: 'Saving PDF...', fraction: .99);
    await tester.pumpWidget(view(stale: true, generating: true));
    expect(find.text('Regenerating'), findsOneWidget);
    expect(find.text('99%'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await tester.pumpWidget(view(stale: false));
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  test('clipboard accepts local image data and SVG, not remote links', () {
    const svg = '<svg xmlns="http://www.w3.org/2000/svg"></svg>';
    expect(decodeStudioClipboardText(svg)?.extension, '.svg');
    final url = 'data:image/svg+xml;base64,${base64Encode(utf8.encode(svg))}';
    expect(decodeStudioClipboardText(url)?.extension, '.svg');
    expect(decodeStudioClipboardText('<img src="$url">')?.extension, '.svg');
    expect(decodeStudioClipboardText('https://example.com/image.png'), isNull);
    expect(decodeStudioClipboardText('data:image/png;base64,SGVsbG8='), isNull);
    expect(decodeStudioClipboardText('plain text'), isNull);
  });

  testWidgets('figure panel has edge-to-edge rows and only paste and replace actions', (tester) async {
    final engine = PdfEngineBridge();
    addTearDown(engine.dispose);
    final draft = StudioDraft(json: '{"sections":[{"heading":"Data Warehouse","blocks":[{"type":"image","caption":"Missing figure","src":""}]}]}');
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child: StudioImagesScreen(embedded: true, draft: draft, mode: StudioMode.notes,
        storage: StudioStorage(null), engine: engine, onChanged: () {}),
    ))));
    await tester.pumpAndSettle();
    expect(find.text('0/1 attached'), findsOneWidget);
    expect(find.byTooltip('Paste image'), findsOneWidget);
    expect(find.byTooltip('Browse'), findsOneWidget);
    expect(find.byTooltip('More figure actions'), findsNothing);
    expect(find.textContaining('Uploaded images'), findsNothing);
    expect(find.widgetWithText(SectionCard, 'Figure & diagram images'), findsOneWidget);
    expect(find.widgetWithText(SectionCard, 'Support page image'), findsOneWidget);
    expect(find.byTooltip('Paste support image'), findsOneWidget);
    final paste = tester.getRect(find.byTooltip('Paste image'));
    final upload = tester.getRect(find.byTooltip('Browse'));
    expect(upload.left - paste.right, inInclusiveRange(0, 14.1));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  test('ready label counts document blocks and figures', () {
    expect(studioReadyLabel('{"sections":[{"blocks":[{"type":"image"},{"type":"table"}]}]}'),
      'Ready: 1 sections, 2 blocks, 1 tables, 1 images');
  });

  testWidgets('generation footer truncates long progress and shows percentage on narrow screens', (tester) async {
    final progress = ValueNotifier<EngineProgress?>((step: 'Preparing a very long figure name that must not push the percentage out of the card', fraction: .24));
    addTearDown(progress.dispose);
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StudioGenerationCard(
      output: null, stale: false, busy: true, generating: true, progress: progress,
      hasJson: true, valid: true, invalid: false, onGenerate: () {},
    ))));
    expect(find.text('24%'), findsOneWidget);
    expect(tester.widget<Text>(find.textContaining('Preparing a very long')).overflow, TextOverflow.ellipsis);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  test('figure detection resolves filenames, inline images and question figure aliases', () {
    final raw = jsonEncode({'sections': [
      {'heading': 'Data Warehouse', 'blocks': [
        {'type': 'image', 'caption': 'Warehouse', 'src': 'WAREHOUSE.png'},
        {'type': 'image', 'caption': 'Inline', 'src': '<svg></svg>'},
        {'type': 'image', 'caption': 'Missing', 'src': ''},
      ]},
    ]});
    final figures = detectStudioFigures(raw, StudioMode.notes);
    expect(figures.length, 3);
    expect(figures.first.section, 'Data Warehouse');
    expect(resolveStudioFigure(figures.first.source, {'warehouse.jpg': '/cache/image.jpg'}), '/cache/image.jpg');
    expect(resolveStudioFigure(figures[1].source, {}), '<svg></svg>');
    expect(resolveStudioFigure(figures[2].source, {}), isNull);
    final pyq = detectStudioFigures('{"questions":[{"text":"Draw","figure":"graph.svg"}]}', StudioMode.pyq);
    expect(pyq.single.field, 'figure');
  });

  testWidgets('block sheet expands, replaces and undoes edits', (tester) async {
    String? saved;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(onPressed: () async {
        saved = await showJsonBlocksSheet(context, '{"meta":{"subject":"Math"},"sections":[]}');
      }, child: const Text('Open')),
    ))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Edit blocks'), findsOneWidget);
    await tester.tap(find.byTooltip('Edit meta'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '{"subject":"Networks"}');
    await tester.tap(find.text('Replace'));
    await tester.pumpAndSettle();
    expect(find.text('Replaced meta'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(jsonDecode(saved!)['meta']['subject'], 'Math');
    expect(tester.takeException(), isNull);
  });

  testWidgets('inline JSON clear can be undone and form uses native text fields', (tester) async {
    var value = '{"subject":"Math"}';
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Column(children: [
      const AppFormField(decoration: InputDecoration(labelText: 'Subject')),
      StudioJsonPanel(value: value, busy: false, onChanged: (v) => value = v,
        onPaste: () {}, onImport: () {}, onSample: () {}, onPrompt: () {},
        onBlocks: () {}, onExpand: () {}),
    ]))));
    final clear = find.byTooltip('Clear JSON');
    await tester.ensureVisible(clear);
    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(value, '');
    expect(find.text('Tap to paste JSON'), findsOneWidget);
    await tester.tap(find.byTooltip('Undo clear'));
    await tester.pumpAndSettle();
    expect(value, '{"subject":"Math"}');
    expect(find.byType(TextFormField), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
