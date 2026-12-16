import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/services/notes_repository.dart';
import 'package:notesnav_app/ui/screens/course_notes_screen.dart';
import 'package:notesnav_app/ui/widgets/app_search_field.dart';
import 'package:notesnav_app/ui/widgets/course_selection_row.dart';
import 'package:notesnav_app/ui/widgets/education_fields.dart';
import 'package:notesnav_app/ui/widgets/section_card.dart';
import 'package:notesnav_app/ui/widgets/ui_spacing.dart';

class _CourseRepo implements NotesRepository {
  final requested = <String>[];

  @override
  Future<List<HierarchyItem>> getUniversities({bool refresh = false}) async =>
      const [HierarchyItem(id: 'uni', name: 'Test University')];

  @override
  Future<List<HierarchyItem>> getBranches(String universityId, {bool refresh = false}) async =>
      const [HierarchyItem(id: 'branch', name: 'CSE')];

  @override
  Future<List<HierarchyItem>> getSemesters(String branchId, {bool refresh = false}) async =>
      const [HierarchyItem(id: 's3', name: '3rd Semester'), HierarchyItem(id: 's4', name: '4th Semester')];

  @override
  Future<List<HierarchyItem>> getSubjects(String semesterId, {bool refresh = false}) async =>
      [HierarchyItem(id: 'subject-$semesterId', name: 'Subject $semesterId')];

  @override
  Future<List<PdfNote>> getCourseNotesAndPyqs(String semId, List<String> subjectIds, {bool refresh = false}) async {
    requested.add(semId);
    return [PdfNote(id: 'note-$semId', title: 'Notes $semId', subjectId: subjectIds.single),
      PdfNote(id: 'pyq-$semId', title: 'PYQ $semId', subjectId: subjectIds.single, isPyq: true)];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('shared course selector below search saves and refreshes course PDFs', (tester) async {
    final repo = _CourseRepo();
    var profile = const UserProfileData(university: 'Test University', branch: 'CSE',
      semester: '3rd Semester', bio: 'Keep this bio');
    var saves = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StatefulBuilder(
      builder: (context, setState) => CourseNotesScreen(
        userEmail: 'student@example.test', profile: profile, repo: repo,
        purchasedIds: const {}, offlineIds: const {},
        onSaveProfile: (next) async {
          saves++;
          setState(() => profile = next);
        },
        onOpenLogin: () {}, onOpenNote: (_) {}, onToggleOffline: (_) {},
      ),
    ))));
    await tester.pumpAndSettle();
    expect(find.text('Notes s3'), findsOneWidget);
    expect(find.text('CSE · 3rd Semester'), findsOneWidget);
    expect(find.text('Test University'), findsNothing);
    final selector = find.byType(CourseSelectionRow);
    expect(tester.getTopLeft(selector).dy - tester.getBottomLeft(find.byType(AppSearchField)).dy,
      UiSpacing.pageGap);
    expect(tester.getTopLeft(find.byType(SectionCard).first).dy -
      tester.getBottomLeft(selector).dy, UiSpacing.courseResultsGap);
    await tester.tap(find.widgetWithText(TextButton, 'Change'));
    await tester.pumpAndSettle();
    expect(find.byType(EducationFields), findsOneWidget);
    await tester.tap(find.text('3rd Semester'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('4th Semester').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Course'));
    await tester.pumpAndSettle();
    expect(saves, 1);
    expect(profile.bio, 'Keep this bio');
    expect(find.text('CSE · 4th Semester'), findsOneWidget);
    expect(find.text('Notes s3'), findsNothing);
    expect(find.text('Notes s4'), findsOneWidget);
    expect(repo.requested, ['s3', 's4']);
    expect(tester.takeException(), isNull);
  });
}
