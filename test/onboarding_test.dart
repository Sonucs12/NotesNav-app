import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/services/notes_repository.dart';
import 'package:notesnav_app/ui/widgets/education_fields.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/screens/onboarding/onboarding_gate.dart';
import 'package:notesnav_app/ui/screens/onboarding/onboarding_screen.dart';
import 'package:notesnav_app/ui/theme.dart';
import 'package:notesnav_app/ui/widgets/notesnav_logo.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedInUser extends Fake implements User {
  @override
  String get uid => 'student';
  @override
  String? get displayName => 'Test Student';
  @override
  String? get email => 'student@example.test';
}

class _OnboardingRepo implements NotesRepository {
  int saves = 0;
  @override
  Future<UserProfileData> getUserProfile(String userId, {bool refresh = false}) async =>
      const UserProfileData(university: 'Test University', branch: 'CSE', semester: '3rd Semester');
  @override
  Future<List<HierarchyItem>> getUniversities({bool refresh = false}) async =>
      const [HierarchyItem(id: 'uni', name: 'Test University')];
  @override
  Future<List<HierarchyItem>> getBranches(String universityId, {bool refresh = false}) async =>
      const [HierarchyItem(id: 'branch', name: 'CSE')];
  @override
  Future<List<HierarchyItem>> getSemesters(String branchId, {bool refresh = false}) async =>
      const [HierarchyItem(id: 'sem', name: '3rd Semester')];
  @override
  Future<void> updateUserEducation(String userId, UserProfileData profile) async { saves++; }
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('post-registration tour reuses features and skips repeated login',
      (tester) async {
    var finished = false;
    await tester.pumpWidget(MaterialApp(home: OnboardingScreen(
      afterSignIn: true, onFinished: () => finished = true,
    )));
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Continue with Google'), findsNothing);
    expect(find.byType(EducationFields), findsNothing);
    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    expect(finished, isTrue);
  });

  testWidgets('onboarding graphics use full width and navigation stays in place', (tester) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: OnboardingScreen(onFinished: () {})));
    await tester.pumpAndSettle();
    final orbit = find.byKey(const ValueKey('onboarding-orbit'));
    expect(tester.getSize(orbit).width, 360);
    final next = tester.getCenter(find.text('Next'));
    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.getCenter(find.text('Next')), next);
    await tester.pumpAndSettle();
    expect(find.textContaining('Study material', findRichText: true), findsOneWidget);
    expect(tester.getSize(orbit).width, 360);
    expect(tester.takeException(), isNull);
  });

  testWidgets('returning signed-in user sees confirmation and existing course without rewriting it', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final repo = _OnboardingRepo();
    var completed = false;
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true), child: child!),
      home: OnboardingScreen(
        allowSkip: true, currentUser: () => _SignedInUser(), repository: repo,
        onFinished: () => completed = true,
      ),
    ));
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
    }
    expect(completed, isFalse);
    expect(find.text('Signed in as Test Student'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsWidgets);
    expect(find.text('Continue with Google'), findsNothing);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.byType(EducationFields), findsOneWidget);
    expect(find.text('Test University'), findsOneWidget);
    expect(find.text('CSE'), findsOneWidget);
    expect(find.text('3rd Semester'), findsOneWidget);
    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    expect(completed, isTrue);
    expect(repo.saves, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tour is full screen, progresses and goes back without a header', (tester) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: appTheme(Brightness.dark),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: OnboardingScreen(onFinished: () {}),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(NotesNavLogo), findsOneWidget);
    expect(find.textContaining('Welcome to', findRichText: true), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Study material', findRichText: true), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Improve tomorrow.', findRichText: true), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Even offline', findRichText: true), findsOneWidget);
    await tester.tap(find.byTooltip('Previous'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Improve tomorrow.', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a newer welcome revision is shown after updating', (tester) async {
    SharedPreferences.setMockInitialValues({onboardingPreferenceKey: onboardingRevision - 1});
    await tester.pumpWidget(MaterialApp(home: OnboardingGate(
      child: const Scaffold(body: Text('Home')),
      tourBuilder: (finish) => Scaffold(body: TextButton(
        onPressed: finish, child: const Text('Updated tour'),
      )),
    )));
    await tester.pumpAndSettle();
    expect(find.text('Updated tour'), findsOneWidget);
    await tester.tap(find.text('Updated tour'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('completion is stored locally and the same tour does not repeat', (tester) async {
    SharedPreferences.setMockInitialValues({});
    Widget app() => MaterialApp(home: OnboardingGate(
      child: const Scaffold(body: Text('Home')),
      tourBuilder: (finish) => Scaffold(body: TextButton(
        onPressed: finish, child: const Text('Finish tour'),
      )),
    ));
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('Finish tour'), findsOneWidget);
    await tester.tap(find.text('Finish tour'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt(onboardingPreferenceKey), onboardingRevision);
    expect(prefs.getInt(onboardingBuildPreferenceKey), isNotNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Finish tour'), findsNothing);
  });
  testWidgets('new installed build offers full onboarding once and optional skip', (tester) async {
    SharedPreferences.setMockInitialValues({
      onboardingPreferenceKey: onboardingRevision,
      onboardingBuildPreferenceKey: 79,
    });
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Widget app(int build) => MaterialApp(
      theme: appTheme(Brightness.dark),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: OnboardingGate(buildNumber: build,
          child: const Scaffold(body: Text('Home'))),
    );
    await tester.pumpWidget(app(80));
    await tester.pumpAndSettle();
    expect(find.textContaining('Welcome to', findRichText: true), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('Even offline', findRichText: true), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
    expect(find.text('Finish'), findsNothing);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt(onboardingBuildPreferenceKey), 80);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app(80));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(find.byType(OnboardingScreen), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app(81));
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingScreen), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(prefs.getInt(onboardingBuildPreferenceKey), 81);
  });

  testWidgets('legacy completed onboarding offers optional skip on a new build', (tester) async {
    SharedPreferences.setMockInitialValues({onboardingPreferenceKey: onboardingRevision});
    await tester.pumpWidget(MaterialApp(home: OnboardingGate(
      buildNumber: 80, child: const Scaffold(body: Text('Home')),
    )));
    await tester.pumpAndSettle();
    expect(tester.widget<OnboardingScreen>(find.byType(OnboardingScreen)).allowSkip, isTrue);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
  });
}
