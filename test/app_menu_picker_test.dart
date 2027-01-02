import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/pdf_studio/widgets/studio_json_panel.dart';
import 'package:notesnav_app/ui/widgets/app_menu_picker.dart';

void main() {
  testWidgets('menu picker shows the current value, opens a menu and reports the pick', (tester) async {
    var value = false;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: StatefulBuilder(
      builder: (context, setState) => AppMenuPicker<bool>(
        value: value, onChanged: (v) => setState(() => value = v),
        options: const [
          AppMenuOption(value: false, label: 'JSON', description: 'Prompt for NotesNav JSON'),
          AppMenuOption(value: true, label: 'Markdown', description: 'Prompt for a raw .md file'),
        ],
      ),
    )))));
    expect(find.text('JSON'), findsOneWidget);
    expect(find.text('Markdown'), findsNothing);
    await tester.tap(find.text('JSON'));
    await tester.pumpAndSettle();
    expect(find.text('Prompt for a raw .md file'), findsOneWidget);
    await tester.tap(find.text('Markdown'));
    await tester.pumpAndSettle();
    expect(value, isTrue);
    expect(find.text('Markdown'), findsOneWidget);
    expect(find.text('Prompt for a raw .md file'), findsNothing);
  });

  testWidgets('disabled picker does not open', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: AppMenuPicker<bool>(
      value: false, enabled: false, onChanged: (_) {},
      options: const [AppMenuOption(value: false, label: 'JSON'), AppMenuOption(value: true, label: 'Markdown')],
    )))));
    await tester.tap(find.text('JSON'));
    await tester.pumpAndSettle();
    expect(find.text('Markdown'), findsNothing);
  });

  testWidgets('empty panel follows the JSON / Markdown choice', (tester) async {
    Widget panel(bool markdown) => MaterialApp(home: Scaffold(body: StudioJsonPanel(
      value: '', busy: false, allowMarkdown: true, markdownMode: markdown, onChanged: (_) {},
      onPaste: () {}, onImport: () {}, onSample: () {}, onPrompt: () {}, onBlocks: () {}, onExpand: () {})));
    await tester.pumpWidget(panel(true));
    expect(find.text('Tap to paste Markdown'), findsOneWidget);
    expect(find.text('Tap to paste JSON'), findsNothing);
    await tester.pumpWidget(panel(false));
    expect(find.text('Tap to paste JSON'), findsOneWidget);
    expect(find.text('Tap to paste Markdown'), findsNothing);
  });
}
