import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/theme.dart';
import 'package:notesnav_app/ui/widgets/confirm_dialog.dart';

void main() {
  testWidgets('confirmation matches DeviceStream mobile dialog style', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    bool? confirmed;
    final theme = appTheme(Brightness.dark);
    await tester.pumpWidget(MaterialApp(theme: theme, home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () async {
          confirmed = await showConfirmDialog(
            context: context, title: 'Delete all offline PDFs?',
            message: 'Remove local downloads?', confirmLabel: 'Delete all', destructive: true,
          );
        },
        child: const Text('Open'),
      ),
    ))));
    expect(theme.dialogTheme.insetPadding, const EdgeInsets.all(24));
    expect(theme.dialogTheme.constraints, const BoxConstraints(minWidth: 320, maxWidth: 480));
    expect(theme.dialogTheme.titleTextStyle?.fontSize, theme.textTheme.titleMedium?.fontSize);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(Material).last).width, greaterThan(0));
    final button = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Delete all'));
    expect(button.style?.backgroundColor?.resolve({}), theme.colorScheme.error);
    expect(button.style?.foregroundColor?.resolve({}), theme.colorScheme.onError);
    expect(find.widgetWithText(TextButton, 'Cancel'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(confirmed, false);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete all'));
    await tester.pumpAndSettle();
    expect(confirmed, true);
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant({TargetPlatform.android}));
}
