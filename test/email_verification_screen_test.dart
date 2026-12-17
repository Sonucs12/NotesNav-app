import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/services/email_auth_service.dart';
import 'package:notesnav_app/ui/screens/email_verification_screen.dart';

class _PendingUser extends Fake implements User {
  @override
  bool get emailVerified => false;
  @override
  List<UserInfo> get providerData => [_PasswordProvider()];
}

class _PasswordProvider extends Fake implements UserInfo {
  @override
  String get providerId => 'password';
}

class _Verification extends EmailAuthService {
  int sends = 0;
  int checks = 0;
  int cancels = 0;
  bool verified = false;
  DateTime? available;

  @override
  Future<void> sendVerification(EmailVerificationSession session) async {
    sends++;
    available = DateTime.now().add(const Duration(seconds: 60));
  }
  @override
  Future<DateTime?> resendAvailableAt(EmailVerificationSession session) async => available;
  @override
  Future<bool> checkVerified(EmailVerificationSession session) async {
    checks++;
    return verified;
  }
  @override
  Future<void> cancelVerification(EmailVerificationSession session) async { cancels++; }
}

void main() {
  const session = EmailVerificationSession(uid: 'student', email: 'student@example.com');
  test('pending password accounts do not enter the account data flow', () {
    expect(verifiedAccount(_PendingUser()), isNull);
    expect(verifiedAccount(null), isNull);
  });
  testWidgets('registration sends once, local cooldown does not poll, verification unlocks', (tester) async {
    final service = _Verification();
    var completed = false;
    await tester.pumpWidget(MaterialApp(home: EmailVerificationScreen(
      session: session, service: service, sendInitially: true,
      onVerified: () => completed = true, onCancelled: () {},
    )));
    await tester.pumpAndSettle();
    expect(service.sends, 1);
    expect(service.checks, 0);
    expect(find.text(session.email), findsOneWidget);
    final resend = find.widgetWithText(TextButton, 'Resend verification email');
    expect(tester.widget<TextButton>(resend).onPressed, isNull);
    await tester.pump(const Duration(seconds: 5));
    expect(service.checks, 0);
    expect(service.sends, 1);
    await tester.tap(find.text("I've verified my email"));
    await tester.pumpAndSettle();
    expect(completed, isFalse);
    expect(service.checks, 1);
    service.verified = true;
    await tester.tap(find.text("I've verified my email"));
    await tester.pumpAndSettle();
    expect(completed, isTrue);
    expect(service.checks, 2);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, "I've verified my email")).onPressed, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('existing pending account checks once without automatically resending', (tester) async {
    final service = _Verification();
    var cancelled = false;
    await tester.pumpWidget(MaterialApp(home: EmailVerificationScreen(
      session: session, service: service, onVerified: () {},
      onCancelled: () => cancelled = true,
    )));
    await tester.pumpAndSettle();
    expect(service.checks, 1);
    expect(service.sends, 0);
    final signOut = find.widgetWithText(TextButton, 'Sign out');
    await tester.ensureVisible(signOut);
    await tester.pumpAndSettle();
    await tester.tap(signOut);
    await tester.pumpAndSettle();
    expect(service.cancels, 1);
    expect(cancelled, isTrue);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Sign out')).onPressed, isNull);
  });
}
