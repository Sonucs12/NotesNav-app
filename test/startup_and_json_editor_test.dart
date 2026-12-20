import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/pdf_studio/screens/json_editor_screen.dart';
import 'package:notesnav_app/ui/widgets/notesnav_logo.dart';
import 'package:notesnav_app/ui/widgets/startup_splash.dart';
import 'package:re_editor/re_editor.dart';

void main() {
  testWidgets('startup uses the book logo and respects light and dark themes', (tester) async {
    for (final brightness in Brightness.values) {
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: brightness),
        home: const StartupSplash(),
      ));
      await tester.pumpAndSettle();
      expect(find.byType(NotesNavLogo), findsOneWidget);
      expect(find.text('Learn • Practice • Grow'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    }
  });

  testWidgets('the full-width JSON editor only offers Save for changed text', (tester) async {
    const initial = '{\n  "sections": []\n}';
    String? saved;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
      TextButton(onPressed: () async {
        saved = await Navigator.push<String>(context, MaterialPageRoute<String>(
          builder: (_) => const JsonEditorScreen(initial: initial)));
      }, child: const Text('Open'))))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final editor = find.byType(CodeEditor);
    expect(tester.getTopLeft(editor).dx, 0);
    expect(tester.getSize(editor).width, tester.getSize(find.byType(JsonEditorScreen)).width);
    final controller = tester.widget<CodeEditor>(editor).controller!;
    expect(find.text('Save'), findsNothing);
    controller.selectAll();
    await tester.pump();
    expect(find.text('Save'), findsNothing);
    controller.text = '{}';
    await tester.pump();
    expect(find.text('Save'), findsOneWidget);
    controller.text = initial;
    await tester.pump();
    expect(find.text('Save'), findsNothing);
    controller.text = '{"sections":[1]}';
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(saved, '{"sections":[1]}');
  });
}
