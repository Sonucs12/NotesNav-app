import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/services/email_auth_service.dart';
import 'package:notesnav_app/ui/screens/email_auth_screen.dart';

class _FakeAuth extends EmailAuthService {
  int submits = 0;
  int resets = 0;
  String? email;
  bool? register;
  @override
  EmailVerificationSession? get pendingVerification => null;
  @override
  Future<bool> authenticate(String email, String password, {required bool register}) async {
    submits++;
    this.email = email;
    this.register = register;
    return register;
  }

  @override
  Future<void> resetPassword(String email) async {
    resets++;
    this.email = email;
  }
}

void main() {
  testWidgets('email registration validates confirmation and uses one auth action', (tester) async {
    final service = _FakeAuth();
    await tester.pumpWidget(MaterialApp(home: EmailAuthScreen(initialSignUp: true, service: service)));
    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(3));
    expect(find.byIcon(Icons.person_add_alt_1_outlined), findsOneWidget);
    await tester.enterText(fields.at(0), 'student@example.com');
    await tester.enterText(fields.at(1), 'password123');
    final emailField = tester.widget<TextFormField>(fields.at(0));
    final heading = tester.widget<Text>(find.text('Create your account'));
    await tester.tap(find.byTooltip('Show password'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(fields.at(0)), same(emailField));
    expect(tester.widget<Text>(find.text('Create your account')), same(heading));
    expect(tester.widget<TextField>(find.byType(TextField).at(1)).obscureText, isFalse);
    await tester.tap(find.byTooltip('Hide password'));
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(2), 'different');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Register'));
    await tester.tap(find.widgetWithText(FilledButton, 'Register'));
    await tester.pumpAndSettle();
    expect(find.text('Passwords do not match.'), findsOneWidget);
    expect(service.submits, 0);
    await tester.enterText(fields.at(2), 'password123');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Register'));
    await tester.tap(find.widgetWithText(FilledButton, 'Register'));
    await tester.pumpAndSettle();
    expect(service.submits, 1);
    expect(service.register, isTrue);
  });
  testWidgets('email login offers password reset and mode switch', (tester) async {
    final service = _FakeAuth();
    await tester.pumpWidget(MaterialApp(home: EmailAuthScreen(service: service)));
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.byIcon(Icons.login_rounded), findsOneWidget);
    expect(tester.widget<Text>(find.text('Sign in to your NotesNav account.')).style?.letterSpacing, 0);
    final gap = tester.getTopLeft(find.text('Sign in to your NotesNav account.')).dy -
      tester.getBottomLeft(find.text('Welcome back')).dy;
    expect(gap, closeTo(3, .1));
    await tester.enterText(find.byType(TextFormField).first, 'student@example.com');
    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();
    expect(service.resets, 1);
    expect(service.email, 'student@example.com');
    await tester.ensureVisible(find.widgetWithText(TextButton, 'Register'));
    await tester.tap(find.widgetWithText(TextButton, 'Register'));
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsNWidgets(3));
    expect(find.text('Forgot password?'), findsNothing);
    expect(find.text('Create your account'), findsOneWidget);
    expect(tester.widget<Text>(find.text('Get started with NotesNav.')).style?.letterSpacing, 0);
    expect(find.byIcon(Icons.person_add_alt_1_outlined), findsOneWidget);
  });
}
