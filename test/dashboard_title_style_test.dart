import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/ui/screens/dashboard_screen.dart';
import 'package:notesnav_app/ui/theme.dart';
import 'package:notesnav_app/ui/widgets/settings_detail_row.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('dashboard uses shared row titles in ${brightness.name} theme', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: appTheme(brightness),
        home: Scaffold(body: DashboardScreen(
          userEmail: null, profile: const UserProfileData(),
          purchasedCount: 0, offlineCount: 3,
          onOpenQuickSearch: () {}, onOpenQuizzes: () {}, onOpenPurchases: () {},
          onOpenOffline: () {}, onOpenMyNotes: () {}, onOpenProfile: () {},
          onOpenPdfStudio: () {},
        )),
      ));
      await tester.pumpAndSettle();
      for (final label in ['Quick Search Notes & PYQs', 'Generate Notes & PDFs',
        'Quizzes & Practice Tests', 'My Notes', 'Offline Library (3)', 'Profile']) {
        final finder = find.text(label);
        expect(finder, findsOneWidget);
        expect(tester.widget<Text>(finder).style, settingsDetailTitleStyle(tester.element(finder)));
      }
      expect(tester.takeException(), isNull);
    });
  }
}
