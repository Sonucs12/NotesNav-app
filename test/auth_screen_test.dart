import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/screens/auth_screen.dart';
import 'package:notesnav_app/ui/screens/onboarding/onboarding_graphics.dart';
import 'package:notesnav_app/ui/theme.dart';
import 'package:notesnav_app/ui/widgets/google_logo.dart';
import 'package:notesnav_app/ui/widgets/notesnav_logo.dart';

void main() {
  testWidgets('mobile auth precedes original slogan; switching preserves artwork', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(theme: appTheme(Brightness.light), home: const AuthScreen()));
    await tester.pumpAndSettle();
    final brand = find.byType(NotesNavBrand);
    expect(brand, findsOneWidget);
    final brandLogo = find.descendant(of: brand, matching: find.byType(NotesNavLogo));
    expect(tester.widget<NotesNavLogo>(brandLogo).size, 32);
    final brandName = find.descendant(of: brand, matching: find.text('NotesNav'));
    final name = tester.widget<Text>(brandName);
    final brandTheme = Theme.of(tester.element(brandName));
    expect(name.style, brandTheme.textTheme.titleLarge?.copyWith(
      fontSize: 20, color: brandTheme.colorScheme.onSurface));
    expect(name.maxLines, 1);
    final heading = find.byKey(const ValueKey('auth-heading'));
    final slogan = find.byKey(const ValueKey('auth-slogan'));
    final art = find.byType(OnboardingGraphics);
    final google = find.text('Continue with Google');
    expect(heading, findsOneWidget);
    expect(google, findsOneWidget);
    expect(find.byType(GoogleLogo), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    final emailOption = find.text('Continue with email');
    await tester.ensureVisible(emailOption);
    await tester.tap(emailOption);
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.text('Forgot password?'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsNothing);
    expect(tester.getTopLeft(heading).dy, lessThan(tester.getTopLeft(art).dy));
    expect(tester.getBottomLeft(art).dy, lessThan(tester.getTopLeft(google).dy));
    expect(tester.getTopLeft(slogan).dy, greaterThan(tester.getBottomLeft(google).dy));
    expect(tester.widget<Text>(slogan).textSpan!.toPlainText(),
      'Your semester notes, already uploaded by someone like you.');
    final original = tester.widget(art);
    await tester.ensureVisible(find.widgetWithText(TextButton, 'Sign up'));
    await tester.tap(find.widgetWithText(TextButton, 'Sign up'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(slogan).textSpan!.toPlainText(),
      'Your notes deserve more than a forgotten folder.');
    expect(tester.widget(art), same(original));
    await tester.ensureVisible(find.widgetWithText(TextButton, 'Login'));
    await tester.tap(find.widgetWithText(TextButton, 'Login'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(slogan).textSpan!.toPlainText(),
      'Your semester notes, already uploaded by someone like you.');
    expect(tester.takeException(), isNull);
  });
}
