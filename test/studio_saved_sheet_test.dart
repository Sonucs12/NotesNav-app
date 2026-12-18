import 'package:flutter/material.dart';
import 'package:notesnav_app/ui/widgets/app_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/pdf_studio/models/studio_models.dart';
import 'package:notesnav_app/features/pdf_studio/screens/generated_pdfs_screen.dart';
import 'package:notesnav_app/features/pdf_studio/services/studio_storage.dart';
import 'package:notesnav_app/ui/widgets/app_bottom_sheet.dart';

class _Storage extends StudioStorage {
  _Storage(this.items) : super(null);
  final List<StudioPdf> items;
  @override
  Future<List<StudioPdf>> list() async => List.of(items);
}

void main() {
  testWidgets('saved PDFs opens in a content-sized sheet and retains selection and editor action', (tester) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final pdf = StudioPdf(id: '1-1', mode: StudioMode.notes, fileName: 'Sample.pdf',
      path: '/test/Sample.pdf', pages: 2, size: 2000, json: '{}', createdAt: 1, draft: StudioDraft());
    final storage = _Storage([pdf]);
    StudioPdf? result;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
      TextButton(onPressed: () async {
        result = await showAppBottomSheet<StudioPdf>(context: context,
          builder: (_) => GeneratedPdfsScreen(storage: storage));
      }, child: const Text('Open saved'))))));
    await tester.tap(find.text('Open saved'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('Saved PDFs'), findsOneWidget);
    expect(tester.getSize(find.byType(GeneratedPdfsScreen)).height, lessThan(360));
    await tester.longPress(find.text('Sample.pdf'));
    await tester.pumpAndSettle();
    expect(find.text('1/1'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    expect(find.byIcon(AppIcons.selectionDownload), findsOneWidget);
    expect(find.byIcon(AppIcons.download), findsNothing);
    await tester.tap(find.byTooltip('Cancel selection'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('File options'));
    await tester.pumpAndSettle();
    expect(find.byIcon(AppIcons.selectionDownload), findsOneWidget);
    await tester.tap(find.text('Insert JSON into editor'));
    await tester.pumpAndSettle();
    expect(result, same(pdf));
    expect(find.byType(GeneratedPdfsScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
