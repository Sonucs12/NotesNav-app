import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/services/notes_repository.dart';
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
  testWidgets('quiz tabs swipe edge to edge and stay synchronized without loading again',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _Repo();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: QuizzesScreen(
      repo: repo, profile: const UserProfileData(), onSaveProfile: (_) async {},
    ))));
    await tester.pumpAndSettle();
    final pager = find.byKey(const ValueKey('quiz-tab-pager'));
    String selected() => tester.widget<AppSegmentedTabs<String>>(
      find.byType(AppSegmentedTabs<String>)).selected;
    expect(selected(), 'all');
    expect(tester.getRect(pager).left, 0);
    expect(tester.getRect(pager).right, 360);
    await tester.drag(pager, const Offset(-300, 0));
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
