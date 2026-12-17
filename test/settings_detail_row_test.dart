import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/theme.dart';
import 'package:notesnav_app/features/pdf_studio/models/studio_models.dart';
import 'package:notesnav_app/features/pdf_studio/widgets/studio_settings.dart';
import 'package:notesnav_app/ui/widgets/settings_detail_row.dart';

void main() {
  testWidgets('PDF settings reuse the shared title-only switch row', (tester) async {
    final draft = StudioDraft();
    final initial = draft.options['boxDefinition'] == true;
    var updates = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => showStudioSettings(context, StudioMode.notes, draft, () => updates++),
        child: const Text('Open settings'),
      ),
    ))));
    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();
    final title = find.text('Definition box');
    expect(find.ancestor(of: title, matching: find.byType(SettingsDetailRow)), findsOneWidget);
    expect(tester.widget<Text>(title).style, settingsDetailTitleStyle(tester.element(title)));
    final row = find.ancestor(of: title, matching: find.byType(SettingsDetailRow));
    final toggle = find.descendant(of: row, matching: find.byType(Switch));
    await tester.ensureVisible(title);
    await tester.pumpAndSettle();
    expect(tester.getCenter(title).dy, closeTo(tester.getCenter(toggle).dy, .1));
    await tester.tap(title);
    await tester.pumpAndSettle();
    expect(draft.options['boxDefinition'], !initial);
    expect(updates, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shared switch stays at the title when description wraps', (tester) async {
    Future<Rect> layout(String subtitle) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Align(
        alignment: Alignment.topLeft, child: SizedBox(width: 280,
          child: SettingsDetailRow(title: 'Auto download updates',
            subtitle: subtitle, trailing: Switch(value: false, onChanged: (_) {})),
        ),
      ))));
      await tester.pumpAndSettle();
      final title = tester.getRect(find.text('Auto download updates'));
      final finder = find.text('Auto download updates');
      final ctx = tester.element(finder);
      final painter = TextPainter(
        text: TextSpan(text: tester.widget<Text>(finder).data,
          style: DefaultTextStyle.of(ctx).style.merge(tester.widget<Text>(finder).style)),
        textDirection: Directionality.of(ctx), textScaler: MediaQuery.textScalerOf(ctx), maxLines: 1,
      )..layout();
      final firstLineCenter = title.top + painter.height / 2;
      painter.dispose();
      expect(tester.getCenter(find.byType(Switch)).dy, closeTo(firstLineCenter, 1));
      expect(tester.getRect(find.text(subtitle)).right,
        lessThan(tester.getRect(find.byType(Switch)).left));
      return tester.getRect(find.byType(Switch));
    }
    final short = await layout('Use Wi-Fi.');
    final long = await layout('Download new updates automatically using Wi-Fi or mobile data when the app starts.');
    expect(long.top, closeTo(short.top, .1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('non-switch settings actions remain vertically centered', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Align(
      alignment: Alignment.topLeft, child: SizedBox(width: 280,
        child: SettingsDetailRow(title: 'Offline Library',
          subtitle: 'A longer description that wraps onto multiple lines.',
          trailing: Icon(Icons.chevron_right)),
      ),
    ))));
    final title = tester.getRect(find.text('Offline Library'));
    final description = tester.getRect(find.text('A longer description that wraps onto multiple lines.'));
    expect(tester.getCenter(find.byIcon(Icons.chevron_right)).dy,
      closeTo((title.top + description.bottom) / 2, .1));
  });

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
      expect(text('Download app updates without asking.').style?.height, 1.25);
      expect(tester.takeException(), isNull);
    }
  });
}
