import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/services/pdf_transfer.dart';
import 'package:notesnav_app/ui/widgets/pdf_loading_progress.dart';

void main() {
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
