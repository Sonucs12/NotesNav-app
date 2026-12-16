import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/theme.dart';
import 'package:notesnav_app/ui/widgets/settings_detail_row.dart';

void main() {
  testWidgets('settings titles and descriptions share storage typography', (tester) async {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      final theme = appTheme(brightness);
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        themeAnimationDuration: Duration.zero,
        home: Scaffold(body: Center(child: SizedBox(width: 320, child: Column(
          children: [
            SettingsDetailRow(
              title: 'Mobile data for updates',
              subtitle: 'Download app updates without asking.',
              trailing: Switch(value: true, onChanged: (_) {}),
            ),
            const SettingsDetailRow(
              title: 'Offline Library',
              subtitle: '0 PDFs · 0 B',
              trailing: IconButton(onPressed: null, icon: Icon(Icons.delete_outline)),
            ),
          ],
        )))),
      ));
      // Theme changes are animated by default; assert after the final frame.
      await tester.pumpAndSettle();
      Text text(String value) => tester.widget<Text>(find.byWidgetPredicate(
        (widget) => widget is Text && widget.data == value,
      ));
      final title = text('Offline Library').style;
      expect(title?.fontWeight, FontWeight.w500);
      expect(title?.letterSpacing, 0);
      expect(title?.color, Color.lerp(theme.colorScheme.onSurface,
        theme.colorScheme.onSurfaceVariant, .65));
      expect(text('Mobile data for updates').style, title);
      final scaled = find.byWidgetPredicate((widget) =>
        widget is Transform && widget.transform.entry(1, 1) == 0.92);
      expect(scaled, findsOneWidget);
      expect(find.descendant(of: scaled, matching: find.byType(Switch)),
        findsOneWidget);
      final transform = tester.widget<Transform>(scaled);
      expect(transform.transform.entry(0, 0), 1);
      expect(transform.transformHitTests, isFalse);
      expect(find.descendant(of: scaled, matching: find.byType(IconButton)),
        findsNothing);
      expect(text('Download app updates without asking.').style,
        text('0 PDFs · 0 B').style);
      expect(tester.takeException(), isNull);
    }
  });
}
