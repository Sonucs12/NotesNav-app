import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/widgets/messages.dart';

void main() {
  testWidgets('shared toasts preserve default, important and explicit durations', (tester) async {
    final key = GlobalKey<ScaffoldMessengerState>();
    late BuildContext screen;
    await tester.pumpWidget(MaterialApp(scaffoldMessengerKey: key,
      home: Scaffold(body: Builder(builder: (context) {
        screen = context;
        return const SizedBox.shrink();
      }))));
    showMessage(screen, 'Normal');
    await tester.pumpAndSettle();
    expect(tester.widget<SnackBar>(find.byType(SnackBar)).duration, const Duration(seconds: 4));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    showMessengerMessage(key.currentState!, 'Important', error: true,
      variant: MessageDuration.important);
    await tester.pumpAndSettle();
    expect(tester.widget<SnackBar>(find.byType(SnackBar)).duration, const Duration(seconds: 8));
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('Important'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    showMessage(screen, 'Custom', variant: MessageDuration.important,
      duration: const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(tester.widget<SnackBar>(find.byType(SnackBar)).duration, const Duration(seconds: 6));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
