import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/ui/screens/my_notes_screen.dart';

void main() {
  testWidgets('My Notes lazily builds posts and retains sign-in action', (tester) async {
    final posts = List.generate(120, (i) => UserPostSummary(
      id: 'post-$i', title: 'Post $i', views: i, likes: i ~/ 2,
    ));
    await tester.view.setSurfaceSize(const Size(400, 800));
    await tester.pumpWidget(MaterialApp(home: MyNotesScreen(
      userEmail: 'student@example.com', posts: posts, loading: false,
      onDeletePost: (_) async {}, onOpenLogin: () {},
    )));
    await tester.pumpAndSettle();
    expect(find.text('Post 0'), findsOneWidget);
    expect(find.text('Post 119'), findsNothing);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(find.text('Post 119'), findsOneWidget);
    await tester.pumpWidget(MaterialApp(home: MyNotesScreen(
      userEmail: null, posts: const [], loading: false,
      onDeletePost: (_) async {}, onOpenLogin: () {},
    )));
    await tester.pumpAndSettle();
    expect(find.text('Sign In'), findsOneWidget);
    await tester.view.resetSurfaceSize();
  });
}
