import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/screens/onboarding/onboarding_gate.dart';
import 'package:notesnav_app/ui/screens/onboarding/onboarding_screen.dart';
import 'package:notesnav_app/ui/theme.dart';
import 'package:notesnav_app/ui/widgets/notesnav_logo.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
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
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Finish tour'), findsNothing);
  });
}
