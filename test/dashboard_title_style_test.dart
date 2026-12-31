import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/screens/dashboard_screen.dart';
import 'package:notesnav_app/features/notices/beu_notices.dart';
import 'package:notesnav_app/ui/theme.dart';
import 'package:notesnav_app/ui/widgets/profile_shortcuts.dart';
import 'package:notesnav_app/ui/widgets/settings_detail_row.dart';

void main() {
  testWidgets('welcome card reuses the shared notices bell and unread count', (tester) async {
    final inbox = BeuInbox.instance;
    final oldCount = inbox.unread.value;
    addTearDown(() => inbox.unread.value = oldCount);
    inbox.unread.value = 3;
    var opened = 0;
    await tester.pumpWidget(MaterialApp(theme: appTheme(Brightness.light),
      home: Scaffold(body: DashboardScreen(name: 'Student',
        onOpenMyNotes: () {}, onOpenQuizzes: () {},
        onOpenFocus: () {}, onOpenStudio: () {},
        onOpenNotices: () => opened++))));
    await tester.pumpAndSettle();
    final bell = find.byType(BeuBell);
    final welcome = find.byType(Card).first;
    expect(find.descendant(of: welcome, matching: bell), findsOneWidget);
    expect(tester.getCenter(bell).dx, greaterThan(tester.getCenter(welcome).dx));
    expect(find.descendant(of: bell, matching: find.text('3')), findsOneWidget);
    await tester.tap(find.byTooltip('Official notices'));
    expect(opened, 1);
    inbox.unread.value = 0;
    await tester.pump();
    expect(find.descendant(of: bell, matching: find.text('3')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('only shortcut gap is reduced and name entrance settles', (tester) async {
    Widget screen() => MaterialApp(theme: appTheme(Brightness.light),
      home: Scaffold(body: DashboardScreen(name: 'Student',
        onOpenMyNotes: () {}, onOpenQuizzes: () {},
        onOpenFocus: () {}, onOpenStudio: () {})));
    await tester.pumpWidget(screen());
    final name = find.text('Student');
    final slide = find.ancestor(of: name, matching: find.byType(SlideTransition)).first;
    expect(tester.widget<SlideTransition>(slide).position.value.dy, lessThan(0));
    await tester.pumpAndSettle();
    expect(tester.widget<SlideTransition>(slide).position.value, Offset.zero);
    expect(find.text('Hiii 😊,'), findsOneWidget);
    final description = find.text('Your study companion for notes, PYQs and quizzes.');
    expect(tester.getTopLeft(description).dy - tester.getBottomLeft(name).dy, closeTo(2, .5));
    final cards = find.byType(Card);
    expect(cards, findsAtLeastNWidgets(3));
    final heading = find.text('Quick access');
    expect(heading, findsOneWidget);
    expect(tester.getTopLeft(heading).dy - tester.getBottomLeft(cards.at(0)).dy, 12);
    expect(tester.getTopLeft(cards.at(1)).dy - tester.getBottomLeft(heading).dy, 8);
    expect(tester.getSize(cards.at(1)).height, 144);
    final mainIcon = find.descendant(of: cards.at(1), matching: find.byIcon(Icons.menu_book_rounded));
    expect(tester.widget<Icon>(mainIcon).size, 32);
    // Shortcuts now sit side by side in a horizontal row.
    expect(tester.getTopLeft(cards.at(2)).dy, tester.getTopLeft(cards.at(1)).dy);
    expect(tester.getTopLeft(cards.at(2)).dx - tester.getTopRight(cards.at(1)).dx, 6);
    await tester.pumpWidget(screen());
    expect(tester.widget<SlideTransition>(slide).position.value, Offset.zero);
  });


  testWidgets('selected university updates the description without restarting the name', (tester) async {
    Widget screen(String university) => MaterialApp(theme: appTheme(Brightness.light),
      home: Scaffold(body: DashboardScreen(name: 'Student', university: university,
        onOpenMyNotes: () {}, onOpenQuizzes: () {},
        onOpenFocus: () {}, onOpenStudio: () {})));
    await tester.pumpWidget(screen('SBTE Bihar'));
    await tester.pumpAndSettle();
    expect(find.text('Your study companion for SBTE Bihar students.'), findsOneWidget);
    final name = find.text('Student');
    final slide = find.ancestor(of: name, matching: find.byType(SlideTransition)).first;
    await tester.pumpWidget(screen('Bihar Engineering University'));
    expect(find.text('Your study companion for Bihar Engineering University students.'), findsOneWidget);
    expect(find.text('Your study companion for SBTE Bihar students.'), findsNothing);
    expect(tester.widget<SlideTransition>(slide).position.value, Offset.zero);
    await tester.pumpWidget(screen(''));
    expect(find.text('Your study companion for notes, PYQs and quizzes.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets('dashboard welcome and student shortcuts in ${brightness.name}', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var notes = 0;
      var quizzes = 0;
      var focus = 0;
      var studio = 0;
      await tester.pumpWidget(MaterialApp(theme: appTheme(brightness),
        home: Scaffold(body: DashboardScreen(name: 'Sonu',
          onOpenMyNotes: () => notes++, onOpenQuizzes: () => quizzes++,
          onOpenFocus: () => focus++, onOpenStudio: () => studio++))));
      await tester.pumpAndSettle();
      expect(find.text('Hiii 😊,'), findsOneWidget);
      expect(find.text('Your study companion for notes, PYQs and quizzes.'), findsOneWidget);
      expect(find.text('Sonu'), findsOneWidget);
      expect(find.text('Your Dashboard'), findsNothing);
      await tester.ensureVisible(find.text('View your notes'));
      await tester.tap(find.text('View your notes'));
      await tester.ensureVisible(find.text('Practice quizzes'));
      await tester.tap(find.text('Practice quizzes'));
      expect(notes, 1);
      expect(quizzes, 1);
      final row = find.byKey(const PageStorageKey('dashboard-quick-access'));
      expect(tester.widget<ListView>(row).scrollDirection, Axis.horizontal);
      expect(find.descendant(of: row, matching: find.byIcon(Icons.arrow_forward_rounded)), findsNothing);
      for (final description in ['Notes, PYQs & PDFs', 'Test and track progress',
        'Stay focused', 'Create study PDFs']) {
        expect(find.descendant(of: row, matching: find.text(description)), findsNothing);
      }
      await tester.drag(row, const Offset(-400, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Focus Mode'));
      await tester.tap(find.text('PDF Studio'));
      expect(focus, 1);
      expect(studio, 1);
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
