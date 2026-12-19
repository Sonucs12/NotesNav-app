import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:pdfium_dart/pdfium_dart.dart' as native;
import 'package:pdfrx/pdfrx.dart';

import 'pdf_heading_detector.dart';

typedef _WeightRequest = ({
  int handle, int pageIndex, String? modulePath, List<PdfHeadingLine> lines,
});

/// Read only the current document. pdfrx retains its native handle and
/// suspends its own PDFium worker until our background operation completes.
Future<List<PdfHeadingLine>> addPdfFontWeights(
  PdfDocument document, int pageIndex, List<PdfHeadingLine> lines,
) async {
  try {
    final weights = await document.useNativeDocumentHandle(
      (handle) => compute(_readFontWeights, (
        handle: handle, pageIndex: pageIndex,
        modulePath: Pdfrx.pdfiumModulePath, lines: lines,
      )),
    );
    return [
      for (var i = 0; i < lines.length; i++)
        (text: lines[i].text, height: lines[i].height, left: lines[i].left,
          right: lines[i].right, top: lines[i].top, bottom: lines[i].bottom,
          boldFraction: weights[i]),
    ];
  } catch (_) {
    // Unsupported backend or unreadable font metadata: keep layout fallback.
    return lines;
  }
}

List<double?> _readFontWeights(_WeightRequest request) {
  final lines = request.lines;
  final result = List<double?>.filled(lines.length, null);
  final pdfium = native.getPdfium(modulePath: request.modulePath);
  final doc = native.FPDF_DOCUMENT.fromAddress(request.handle);
  final page = pdfium.FPDF_LoadPage(doc, request.pageIndex);
  if (page == nullptr) return result;
  try {
    // Rotated pages can use a different coordinate transform.
    if (pdfium.FPDFPage_GetRotation(page) != 0) return result;
    final textPage = pdfium.FPDFText_LoadPage(page);
    if (textPage == nullptr) return result;
    try {
      return using((arena) {
        final count = pdfium.FPDFText_CountChars(textPage);
        if (count <= 0 || count > 20000) return result;
        final bounds = arena<native.FS_RECTF>();
        if (pdfium.FPDF_GetPageBoundingBox(page, bounds) == 0) return result;
        final xOrigin = bounds.ref.left.toDouble();
        final yOrigin = bounds.ref.bottom.toDouble();
        final left = arena<Double>();
        final right = arena<Double>();
        final bottom = arena<Double>();
        final top = arena<Double>();
        final expected = [for (final line in lines)
          line.text.replaceAll(RegExp(r'\s'), '').runes.length];
        final matched = List<int>.filled(lines.length, 0);
        final known = List<int>.filled(lines.length, 0);
        final bold = List<int>.filled(lines.length, 0);
        // A small vertical index avoids comparing every glyph with every line.
        final buckets = <int, List<int>>{};
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i];
          if (line.top - line.bottom > 100 || expected[i] == 0) continue;
          for (var y = (line.bottom / 16).floor(); y <= (line.top / 16).floor(); y++) {
            (buckets[y] ??= []).add(i);
          }
        }
        for (var c = 0; c < count; c++) {
          final code = pdfium.FPDFText_GetUnicode(textPage, c);
          if (code <= 32 || code == 160 || code > 0x10ffff) continue;
          if (pdfium.FPDFText_GetCharBox(textPage, c, left, right, bottom, top) == 0) continue;
          if (right.value <= left.value || top.value <= bottom.value) continue;
          final x = (left.value + right.value) / 2 - xOrigin;
          final y = (bottom.value + top.value) / 2 - yOrigin;
          if (!x.isFinite || !y.isFinite) continue;
          int? best;
          var distance = double.infinity;
          for (final i in buckets[(y / 16).floor()] ?? const <int>[]) {
            final line = lines[i];
            if (x < line.left || x > line.right || y < line.bottom || y > line.top) continue;
            final d = (y - (line.top + line.bottom) / 2).abs();
            if (d < distance) { distance = d; best = i; }
          }
          if (best == null) continue;
          matched[best]++;
          final weight = pdfium.FPDFText_GetFontWeight(textPage, c);
          if (weight < 100 || weight > 1000) continue;
          known[best]++;
          if (weight >= 600) bold[best]++;
        }
        for (var i = 0; i < lines.length; i++) {
          // Ignore ambiguous geometry, ligature mismatches and missing weights.
          if (expected[i] > 0 && matched[i] >= expected[i] * .7 &&
              matched[i] <= expected[i] * 1.2 && known[i] >= matched[i] * .8 &&
              known[i] > 0) {
            result[i] = bold[i] / known[i];
          }
        }
        return result;
      });
    } finally {
      pdfium.FPDFText_ClosePage(textPage);
    }
  } finally {
    pdfium.FPDF_ClosePage(page);
  }
}
