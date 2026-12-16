import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/screens/dashboard_screen.dart';
import 'package:notesnav_app/ui/theme.dart';
import 'package:notesnav_app/ui/widgets/profile_shortcuts.dart';
import 'package:notesnav_app/ui/widgets/settings_detail_row.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('dashboard welcome and student shortcuts in ${brightness.name}', (tester) async {
      var notes = 0;
      var quizzes = 0;
      await tester.pumpWidget(MaterialApp(theme: appTheme(brightness),
        home: Scaffold(body: DashboardScreen(name: 'Sonu',
          onOpenMyNotes: () => notes++, onOpenQuizzes: () => quizzes++))));
      await tester.pumpAndSettle();
      expect(find.text('Welcome,'), findsOneWidget);
      expect(find.text('Sonu'), findsOneWidget);
      expect(find.text('Your Dashboard'), findsNothing);
      await tester.tap(find.text('View your notes'));
      await tester.tap(find.text('Practice quizzes'));
      expect(notes, 1);
      expect(quizzes, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('profile shortcuts retain shared row styles in ${brightness.name}', (tester) async {
      await tester.pumpWidget(MaterialApp(theme: appTheme(brightness),
        home: Scaffold(body: SingleChildScrollView(child: ProfileShortcuts(
          offlineCount: 3, onOpenQuickSearch: () {}, onOpenQuizzes: () {},
          onOpenOffline: () {}, onOpenMyNotes: () {}, onOpenPdfStudio: () {},
        )))));
      for (final label in ['Quick Search Notes & PYQs', 'Generate Notes & PDFs',
        'Quizzes & Practice Tests', 'My Notes', 'Offline Library (3)']) {
        final finder = find.text(label);
        expect(finder, findsOneWidget);
        expect(tester.widget<Text>(finder).style, settingsDetailTitleStyle(tester.element(finder)));
      }
      expect(find.text('Profile'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
