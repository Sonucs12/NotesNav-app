import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/services/google_account_history.dart';
import 'package:notesnav_app/ui/widgets/google_account_sheet.dart';
import 'package:notesnav_app/ui/widgets/app_search_field.dart';
import 'package:notesnav_app/ui/widgets/theme_crossfade.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Google history remembers unique display details without credentials', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final history = GoogleAccountHistory();
    const first = RememberedGoogleAccount(email: 'student@example.com', name: 'Student');
    const second = RememberedGoogleAccount(email: 'other@example.com', name: 'Other');
    await history.remember(first);
    await history.remember(second);
    await history.remember(const RememberedGoogleAccount(email: 'STUDENT@example.com', name: 'Student'));
    final reopened = GoogleAccountHistory();
    expect((await reopened.load()).map((e) => e.key), [first.key, second.key]);
    await reopened.remove(first);
    expect((await reopened.load()).single.key, second.key);
    final stored = await const FlutterSecureStorage().readAll();
    expect(stored.values.join(), isNot(contains('token')));
    expect(stored.values.join(), isNot(contains('password')));
  });

  testWidgets('remembered account chooser can select, forget or use another account', (tester) async {
    const account = RememberedGoogleAccount(email: 'student@example.com', name: 'Student');
    GoogleAccountChoice? chosen;
    var removed = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
      TextButton(onPressed: () async {
        chosen = await showGoogleAccountSheet(context: context, accounts: const [account],
          onRemove: (_) async { removed++; });
      }, child: const Text('Choose'))))));
    await tester.tap(find.text('Choose'));
    await tester.pumpAndSettle();
    expect(find.text(account.email), findsOneWidget);
    await tester.tap(find.text('Student'));
    await tester.pumpAndSettle();
    expect(chosen?.account?.key, account.key);
    await tester.tap(find.text('Choose'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Forget account'));
    await tester.pumpAndSettle();
    expect(removed, 1);
    expect(find.text(account.email), findsNothing);
    await tester.tap(find.text('Login with another account'));
    await tester.pumpAndSettle();
    expect(chosen, isNotNull);
    expect(chosen?.account, isNull);
  });

  testWidgets('shared search text and hint use normal 16sp', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AppSearchField(
      hintText: 'Search', onChanged: (_) {}))));
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.style?.fontSize, 16);
    expect(field.style?.fontWeight, FontWeight.w400);
    expect(field.decoration?.hintStyle?.fontSize, 16);
  });

  testWidgets('theme changes once and does not rebuild dependants on fade ticks', (tester) async {
    final mode = ValueNotifier('light');
    addTearDown(mode.dispose);
    var builds = 0;
    final home = Builder(builder: (context) {
      builds++;
      return Scaffold(body: Text(Theme.of(context).brightness.name));
    });
    final light = ThemeData.light(), dark = ThemeData.dark();
    await tester.pumpWidget(ThemeCrossfade(mode: mode, child: home,
      captureFrame: (_, __) {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        canvas.drawColor(Colors.white, BlendMode.src);
        final picture = recorder.endRecording();
        final image = picture.toImageSync(1, 1);
        picture.dispose();
        return image;
      },
      builder: (_, brightness, duration, child) => MaterialApp(
        theme: light, darkTheme: dark,
        themeAnimationDuration: duration,
        themeAnimationCurve: ThemeCrossfade.curve,
        themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
        home: child,
      )));
    await tester.pumpAndSettle();
    final initial = builds;
    mode.value = 'dark';
    await tester.pump();
    expect(find.text('dark'), findsOneWidget);
    expect(builds, greaterThan(initial));
    final updated = builds;
    final frame = find.byKey(const ValueKey('theme-transition-frame'));
    expect(frame, findsOneWidget);
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeAnimationDuration, Duration.zero);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 100));
    expect(frame, findsOneWidget);
    expect(builds, updated);
    await tester.pumpAndSettle();
    expect(frame, findsNothing);
    expect(builds, updated);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('failed capture uses animated theme fallback and preserves home state', (tester) async {
    final mode = ValueNotifier('light');
    addTearDown(mode.dispose);
    final light = ThemeData.light(), dark = ThemeData.dark();
    final controller = TextEditingController(text: 'Keep my search');
    addTearDown(controller.dispose);
    final home = Scaffold(body: TextField(controller: controller));
    await tester.pumpWidget(ThemeCrossfade(mode: mode, child: home,
      captureFrame: (_, __) => null,
      builder: (_, brightness, duration, child) => MaterialApp(
        theme: light, darkTheme: dark, themeAnimationDuration: duration,
        themeAnimationCurve: ThemeCrossfade.curve,
        themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
        home: child,
      )));
    await tester.pumpAndSettle();
    final state = tester.state(find.byType(TextField));
    mode.value = 'dark';
    await tester.pump();
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeAnimationDuration,
      ThemeCrossfade.duration);
    await tester.pump(const Duration(milliseconds: 175));
    final middle = Theme.of(tester.element(find.byType(TextField))).colorScheme.surface;
    expect(middle, isNot(light.colorScheme.surface));
    expect(middle, isNot(dark.colorScheme.surface));
    await tester.pumpAndSettle();
    expect(Theme.of(tester.element(find.byType(TextField))).brightness, Brightness.dark);
    expect(tester.state(find.byType(TextField)), same(state));
    expect(controller.text, 'Keep my search');
    await tester.pumpWidget(const SizedBox());
  });
}
