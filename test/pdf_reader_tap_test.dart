import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/widgets/pdf_reader_tap.dart';
import 'package:pdfrx/pdfrx.dart';

void main() {
  test('first tap clears selected text; next tap can toggle fullscreen', () {
    expect(pdfReaderTapAction(type: PdfViewerGeneralTapType.tap, hasSelection: true),
      PdfReaderTapAction.clearSelection);
    expect(pdfReaderTapAction(type: PdfViewerGeneralTapType.tap, hasSelection: false),
      PdfReaderTapAction.fullscreen);
  });

  test('double tap preserves zoom without a selection and clears a selection first', () {
    expect(pdfReaderTapAction(type: PdfViewerGeneralTapType.doubleTap, hasSelection: false),
      PdfReaderTapAction.zoom);
    expect(pdfReaderTapAction(type: PdfViewerGeneralTapType.doubleTap, hasSelection: true),
      PdfReaderTapAction.clearSelection);
  });

  test('long press and secondary tap keep the native selection actions', () {
    for (final type in [PdfViewerGeneralTapType.longPress, PdfViewerGeneralTapType.secondaryTap]) {
      for (final selected in [true, false]) {
        expect(pdfReaderTapAction(type: type, hasSelection: selected), PdfReaderTapAction.native);
      }
    }
  });
}
