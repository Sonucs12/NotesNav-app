import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/pdf_studio/widgets/studio_prompt_sheet.dart';
import 'package:notesnav_app/ui/widgets/app_bottom_sheet.dart';
import 'package:notesnav_app/ui/widgets/app_progress.dart';

void main() {
  testWidgets('prompt scrolls independently and copy stays in title', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final prompt = List.generate(160, (i) => 'Prompt line $i').join('\n');
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
      TextButton(onPressed: () => showAppBottomSheet<void>(context: context,
        builder: (_) => StudioPromptSheet(title: 'AI prompt', text: prompt)),
        child: const Text('Open prompt'))))));
    await tester.tap(find.text('Open prompt'));
    await tester.pumpAndSettle();
    final scroll = find.descendant(of: find.byType(StudioPromptSheet), matching: find.byType(SingleChildScrollView));
    final controller = tester.widget<SingleChildScrollView>(scroll).controller!;
    final sheet = tester.getRect(find.byType(StudioPromptSheet));
    final scrollbar = tester.getRect(find.descendant(
      of: find.byType(StudioPromptSheet), matching: find.byType(Scrollbar)));
    expect(scrollbar.right, closeTo(sheet.right, .1));
    expect(scrollbar.left, closeTo(sheet.left, .1));
    final promptRect = tester.getRect(find.text(prompt));
    expect(promptRect.left - sheet.left, closeTo(16, .1));
    expect(sheet.right - promptRect.right, greaterThanOrEqualTo(16));
    final header = tester.getTopLeft(find.text('AI prompt'));
    await tester.drag(scroll, const Offset(0, -250));
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(0));
    expect(tester.getTopLeft(find.text('AI prompt')), header);
    await tester.tap(find.byTooltip('Copy prompt'));
    await tester.pump();
    expect(copied, prompt);
    expect(find.byType(StudioPromptSheet), findsOneWidget);
    expect(tester.takeException(), isNull);
    Navigator.of(tester.element(find.byType(StudioPromptSheet))).pop();
    await tester.pumpAndSettle();
  });

  testWidgets('shared progress animates to real value and rounds ends', (tester) async {
    Widget view(double value) => MaterialApp(home: Scaffold(body: AppLinearProgress(value: value)));
    await tester.pumpWidget(view(.2));
    await tester.pumpAndSettle();
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, .2);
    await tester.pumpWidget(view(.8));
    await tester.pump(const Duration(milliseconds: 70));
    final midway = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value!;
    expect(midway, greaterThan(.2));
    expect(midway, lessThan(.8));
    await tester.pumpAndSettle();
    final bar = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(bar.value, .8);
    expect(bar.borderRadius, BorderRadius.circular(3));
  });
}
