import 'dart:math' as math;

/// Plain data transferred to the background isolate, not native PDF handles.
typedef PdfHeadingLine = ({String text, double height, double left, double top,
  double right, double bottom});
typedef PdfHeadingPage = ({int page, double height, List<PdfHeadingLine> lines});
typedef DetectedPdfHeading = ({String title, int page, int depth,
  double left, double top, double right, double bottom});

double _median(List<double> values) {
  if (values.isEmpty) return 0;
  values.sort();
  return values[values.length ~/ 2];
}

/// Estimate typography from glyph bounds. Numbering and layout are hints,
/// not proof of document structure. Do not treat ordinary body text as titles.
List<DetectedPdfHeading> detectPdfHeadings(List<PdfHeadingPage> pages) {
  final results = <DetectedPdfHeading>[];
  final section = RegExp(r'^(unit|chapter|module|part|section)\s*[-:–]?\s*(?:\d+|[ivxlcdm]+)\b',
    caseSensitive: false);
  final numbered = RegExp(r'^(\d{1,2}(?:\.\d{1,2}){0,5})[.)]?\s+\S');
  final common = RegExp(r'^(introduction|overview|definition|objectives|applications|advantages|disadvantages|types|classification|summary|conclusion|references|bibliography|working principle|architecture|features|examples)(?:\s+(?:of|to|and|for)\b.{1,65})?:?$',
    caseSensitive: false);
  for (final page in pages) {
    final lines = page.lines.where((line) => line.height > 0 && line.height.isFinite).toList();
    if (lines.isEmpty) continue;
    final body = lines.where((line) => line.text.trim().length >= 65).map((line) => line.height).toList();
    final typical = _median(body.length >= 2 ? body : lines.map((line) => line.height).toList());
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final text = line.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (text.length < 3 || text.length > 140 || text.split(' ').length > 18) continue;
      if (!RegExp(r'[A-Za-z\u0900-\u097F]').hasMatch(text)) continue;
      if (RegExp(r'^(page\s*\d+|https?://|www\.|copyright\b|[-•●▪])', caseSensitive: false).hasMatch(text)) continue;
      final isSection = section.hasMatch(text);
      final number = numbered.firstMatch(text);
      final ratio = typical > 0 ? line.height / typical : 1.0;
      final before = i > 0 ? (lines[i-1].bottom - line.top).abs() : typical;
      final after = i+1 < lines.length ? (line.bottom - lines[i+1].top).abs() : typical;
      final separated = math.max(before,after) > typical * .65;
      final isCommon = common.hasMatch(text);
      final caps = text.contains(RegExp(r'[A-Z]')) && text == text.toUpperCase();
      // Keep explicit unit/chapter titles; avoid numbered exercises and sentences.
      if (!isSection && (text.endsWith('.') || text.endsWith('?') || text.endsWith('!'))) continue;
      if (!isSection && line.top > page.height * .96 && ratio < 1.4) continue;
      if (!isSection && line.bottom < page.height * .035) continue;
      final subnumber = number?.group(1)?.contains('.') == true;
      final recognized = isSection || (subnumber && (ratio >= 1.03 || separated)) ||
        (ratio >= 1.23 && (separated || ratio >= 1.48)) ||
        (isCommon && (separated || ratio >= 1.03)) ||
        (caps && ratio >= 1.08 && separated && text.length >= 6);
      if (!recognized) continue;
      final depth = isSection ? 0 : subnumber
          ? (number!.group(1)!.split('.').length - 1).clamp(1, 5).toInt()
          : ratio >= 1.55 && !isCommon ? 0 : 1;
      results.add((title: text, page: page.page, depth: depth,
        left: line.left, top: line.top, right: line.right, bottom: line.bottom));
    }
  }
  return results;
}
