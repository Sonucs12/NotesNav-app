import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/screens/about_screen.dart';
import 'package:notesnav_app/ui/screens/onboarding/onboarding_graphics.dart';

void main() {
  testWidgets('About shows vector art, course information and working explore navigation',
      (tester) async {
    bool? result;
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: Scaffold(body: Builder(builder: (context) => TextButton(
        child: const Text('Open About'),
        onPressed: () async {
          result = await Navigator.of(context).push<bool>(
            MaterialPageRoute(builder: (_) => const AboutScreen()),
          );
        },
      ))),
    ));
    await tester.tap(find.text('Open About'));
    await tester.pumpAndSettle();
    expect(find.byType(AboutScreen), findsOneWidget);
    expect(find.byType(OnboardingGraphics), findsNWidgets(7));
    expect(find.textContaining('Bihar Engineering University', findRichText: true), findsOneWidget);
    expect(find.textContaining('State Board of Technical Education', findRichText: true), findsOneWidget);
    expect(find.text('Offline Library & Library Space'), findsOneWidget);
    expect(find.byTooltip('Visit Website'), findsOneWidget);
    expect(find.text('How to use Official notices'), findsOneWidget);
    expect(find.text('How to use Focus Mode'), findsOneWidget);
    expect(find.text('Web search'), findsOneWidget);
    expect(find.textContaining('GitHub', findRichText: true), findsOneWidget);
    expect(find.textContaining('Google Drive', findRichText: true), findsOneWidget);
    await tester.ensureVisible(find.text('How to use Web search'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('How to use Web search'));
    await tester.pumpAndSettle();
    expect(find.text('What is Web search?'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Explore'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Explore'));
    await tester.pumpAndSettle();
    expect(result, true);
    expect(find.byType(AboutScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
