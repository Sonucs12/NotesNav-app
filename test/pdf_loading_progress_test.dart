import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/services/pdf_transfer.dart';
import 'package:notesnav_app/ui/widgets/pdf_loading_progress.dart';
import 'package:notesnav_app/ui/widgets/app_progress.dart';

void main() {
  testWidgets('shared loading icon isolates animation and honors reduced motion', (tester) async {
    var builds = 0;
    Widget view(bool reduced) => MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced), child: child!),
      home: Scaffold(body: Builder(builder: (_) {
        builds++;
        return const AppLoadingIndicator();
      })),
    );
    await tester.pumpWidget(view(false));
    final initial = builds;
    final indicator = find.byType(CircularProgressIndicator);
    expect(tester.widget<CircularProgressIndicator>(indicator).value, isNull);
    expect(find.ancestor(of: indicator, matching: find.byType(RepaintBoundary)), findsWidgets);
    await tester.pump(const Duration(milliseconds: 400));
    expect(builds, initial);
    await tester.pumpWidget(view(true));
    await tester.pumpAndSettle();
    expect(tester.widget<CircularProgressIndicator>(indicator).value, .25);
  });

  testWidgets('download progress only rebuilds the progress area', (tester) async {
    final progress = ValueNotifier<PdfLoadingSnapshot>(const
      (received: 0, total: null, phase: PdfTransferPhase.downloading));
    var parentBuilds = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) {
        parentBuilds++;
        return PdfLoadingProgress(progress: progress);
      },
    ))));
    expect(find.text('Loading PDF…'), findsOneWidget);
    final count = parentBuilds;
    progress.value = const (received: 512, total: 1024, phase: PdfTransferPhase.downloading);
    await tester.pump();
    expect(find.textContaining('50%'), findsOneWidget);
    expect(parentBuilds, count);
    progress.value = const (received: 512, total: 1024, phase: PdfTransferPhase.waiting);
    await tester.pump();
    expect(find.textContaining('Waiting for internet'), findsOneWidget);
    expect(parentBuilds, count);
    await tester.pumpWidget(const SizedBox.shrink());
    progress.dispose();
  });
}
