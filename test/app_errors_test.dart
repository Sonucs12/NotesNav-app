import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/services/app_errors.dart';
import 'package:notesnav_app/ui/widgets/messages.dart';

void main() {
  test('raw exceptions are not displayed', () {
    expect(friendlyError(Exception('private internal detail')), 'Something went wrong. Please try again.');
    expect(friendlyError(const SocketException('raw')), contains('internet connection'));
    expect(updateDownloadError(1006), contains('storage'));
    expect(updateDownloadError(null), isNot(contains('unknown')));
  });
  testWidgets('error notices use the bottom snackbar', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Builder(builder: (context) => TextButton(
        onPressed: () => showError(context, Exception('technical details'), fallback: 'Could not download the update.'),
        child: const Text('Retry'),
      ))),
    ));
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('Could not download the update.'), findsOneWidget);
    expect(find.textContaining('technical details'), findsNothing);
  });
}
