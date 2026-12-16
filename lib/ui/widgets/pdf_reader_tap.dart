import 'package:pdfrx/pdfrx.dart';

enum PdfReaderTapAction { clearSelection, fullscreen, zoom, native }

/// A tap that dismisses a selection must never also change the reader mode.
/// Long presses and secondary clicks retain pdfrx's native text tools.
PdfReaderTapAction pdfReaderTapAction({
  required PdfViewerGeneralTapType type,
  required bool hasSelection,
}) {
  switch (type) {
    case PdfViewerGeneralTapType.tap:
      return hasSelection ? PdfReaderTapAction.clearSelection : PdfReaderTapAction.fullscreen;
    case PdfViewerGeneralTapType.doubleTap:
      return hasSelection ? PdfReaderTapAction.clearSelection : PdfReaderTapAction.zoom;
    default:
      return PdfReaderTapAction.native;
  }
}
