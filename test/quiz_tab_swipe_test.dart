import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/services/notes_repository.dart';
import 'package:notesnav_app/services/quiz_attempt_service.dart';
import 'package:notesnav_app/services/quiz_attempt_store.dart';
import 'package:notesnav_app/ui/screens/quizzes_screen.dart';
import 'package:notesnav_app/ui/widgets/app_segmented_tabs.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo implements NotesRepository {
  int calls = 0;
  @override
  Future<List<QuizMetadata>> getQuizzes({bool refresh = false}) async {
    calls++;
    return const [QuizMetadata(id: 'q', title: 'Networks', subject: 'CSE', totalQuestions: 10)];
  }
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('account changes immediately replace quiz history without refetching catalog', (tester) async {
    SharedPreferences.setMockInitialValues({});
    QuizAttemptRecord record(String title) => QuizAttemptRecord(
      quizId: 'q', quizTitle: title, subject: 'CSE', mode: 'test',
      score: 2, total: 1, completedAtIso: '2026-12-17T12:00:00');
    await QuizAttemptService(store: PreferencesQuizAttemptStore()).saveAttempt(record('Guest result'));
    await QuizAttemptService(userId: 'a', store: PreferencesQuizAttemptStore()).saveAttempt(record('Account A result'));
    await QuizAttemptService(userId: 'b', store: PreferencesQuizAttemptStore()).saveAttempt(record('Account B result'));
    final repo = _Repo();
    final attemptStore = PreferencesQuizAttemptStore();
    String? uid;
    late StateSetter update;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StatefulBuilder(
      builder: (context, setState) {
        update = setState;
        return QuizzesScreen(attemptStore: attemptStore, repo: repo, profile: const UserProfileData(),
          userId: uid, isSignedIn: uid != null, onSaveProfile: (_) async {},
          onOpenLogin: () {});
      },
    ))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('Guest result'), findsOneWidget);
    update(() => uid = 'a');
    await tester.pumpAndSettle();
    expect(find.text('Guest result'), findsNothing);
    expect(find.text('Account A result'), findsOneWidget);
    update(() => uid = 'b');
    await tester.pumpAndSettle();
    expect(find.text('Account A result'), findsNothing);
    expect(find.text('Account B result'), findsOneWidget);
    update(() => uid = null);
    await tester.pumpAndSettle();
    expect(find.text('Account B result'), findsNothing);
    expect(find.text('Guest result'), findsOneWidget);
    expect(repo.calls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('quiz tabs swipe edge to edge and stay synchronized without loading again',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _Repo();
    final attemptStore = PreferencesQuizAttemptStore();
    var logins = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: QuizzesScreen(
      attemptStore: attemptStore,      repo: repo, profile: const UserProfileData(), onSaveProfile: (_) async {},
      isSignedIn: false, onOpenLogin: () => logins++,
    ))));
    await tester.pumpAndSettle();
    final pager = find.byKey(const ValueKey('quiz-tab-pager'));
    String selected() => tester.widget<AppSegmentedTabs<String>>(
      find.byType(AppSegmentedTabs<String>)).selected;
    expect(selected(), 'all');
    await tester.tap(find.widgetWithText(TextButton, 'Login').hitTestable());
    await tester.pumpAndSettle();
    expect(logins, 1);
    expect(find.text('Personalize Course'), findsNothing);
    expect(tester.getRect(pager).left, 0);
    expect(tester.getRect(pager).right, 360);
    final gesture = await tester.startGesture(tester.getCenter(pager));
    await gesture.moveBy(const Offset(-120, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(-100, 0));
    await tester.pump();
    final fades = tester.widgetList<Opacity>(find.descendant(
      of: pager, matching: find.byType(Opacity)));
    expect(fades.any((w) => w.opacity > .7 && w.opacity < 1), isTrue);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(selected(), 'history');
    expect(find.text('Recent Attempts (0)').hitTestable(), findsOneWidget);
    await tester.drag(pager, const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(selected(), 'all');
    await tester.tap(find.text('For You'));
    await tester.pumpAndSettle();
    expect(selected(), 'for_you');
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(selected(), 'all');
    expect(repo.calls, 1);
    expect(tester.takeException(), isNull);
  });
}
