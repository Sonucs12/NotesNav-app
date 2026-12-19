/// Plain data transferred to the background isolate, not native PDF handles.
typedef PdfHeadingLine = ({String text, double height, double left, double top,
  double right, double bottom, double? boldFraction});
typedef PdfHeadingPage = ({int page, double height, List<PdfHeadingLine> lines});
typedef DetectedPdfHeading = ({String title, int page, int depth,
  double left, double top, double right, double bottom});

final _section = RegExp(r'^(unit|chapter|module|part|section)\s*[-:–]?\s*(?:\d+|[ivxlcdm]+)\b',
  caseSensitive: false);
final _numbered = RegExp(r'^(\d{1,2}(?:\.\d{1,2}){0,5})[.)]?\s+(\S.*)$');
final _common = RegExp(r'^(introduction|overview|definition|objectives|applications|advantages|disadvantages|types|classification|summary|conclusion|references|bibliography|working principle|architecture|features|examples)(?:\s+(?:of|to|and|for)\b.{1,65})?:?$',
  caseSensitive: false);
final _excluded = RegExp(r'^(?:notes\s*nav\b|page\s*\d+|https?://|www\.|copyright\b|[-•●▪]|\[|(?:answer|solution|ans|sol|proof|figure|fig|table|step)\s*[:.]|(?:step|figure|fig|table)\s+\d+\b|(?:beu|sbte)\s+(?:mvvi|vvi|pyq)\b)',
  caseSensitive: false);
final _sentence = RegExp(r'^(?:this|these|those|it|they|we|you|there|let|hence|therefore|thus|then|now|where|given|find|calculate|solve|show that|prove that|consider|using|substituting)\b|\b(?:is|are|was|were|has|have|can be|will be|must be)\b',
  caseSensitive: false);

bool isPdfSectionHeading(String text) => _section.hasMatch(text);

double _median(List<double> values) {
  if (values.isEmpty) return 0;
  values.sort();
  return values[values.length ~/ 2];
}

bool _looksLikeMath(String text) {
  if (RegExp(r'[=≠≤≥±×÷∑∫√∂∞∏→←<>^{}|]').hasMatch(text)) return true;
  if (RegExp(r'\d\s*[+\-*/]\s*[\dA-Za-z(]|\b[xyz]\s*[+\-*/]\s*[\dxyz(]',
      caseSensitive: false).hasMatch(text)) return true;
  if (RegExp(r'^(?:d[xyztr]|[A-Za-z]\d*|[α-ωΑ-Ω])\s*\(').hasMatch(text)) return true;
  if ('('.allMatches(text).length != ')'.allMatches(text).length) return true;
  final words = RegExp(r'[A-Za-z\u0900-\u097F]{2,}').allMatches(text).length;
  return words == 0;
}

bool _looksLikeTitle(String text) {
  final words = RegExp(r'[A-Za-z]+').allMatches(text).map((m) => m.group(0)!).toList();
  if (words.isEmpty) return false;
  final significant = words.where((word) => !const {
    'a', 'an', 'the', 'of', 'and', 'or', 'to', 'in', 'for', 'with', 'on', 'by', 'from'
  }.contains(word.toLowerCase())).toList();
  if (significant.isEmpty) return false;
  final capitalized = significant.where((word) =>
    RegExp(r'^[A-Z]').hasMatch(word)).length;
  return capitalized * 3 >= significant.length * 2;
}

/// Prefer measured font weight. Use layout heuristics only when typography
/// is unavailable or the document uses bold for ordinary body text.
List<DetectedPdfHeading> detectPdfHeadings(List<PdfHeadingPage> pages, {
  bool inSection = false,
  int? previousDepth,
}) {
  final results = <DetectedPdfHeading>[];
  for (final page in pages) {
    final lines = page.lines.where((line) => line.height > 0 && line.height.isFinite).toList();
    if (lines.isEmpty) continue;
    final prose = lines.where((line) => line.text.trim().length >= 45 &&
      !_looksLikeMath(line.text) && !_excluded.hasMatch(line.text.trim()))
      .map((line) => line.height).toList();
    final typical = _median(prose.length >= 2 ? prose : lines.map((line) => line.height).toList());
    final weightedBody = lines.where((line) => line.text.trim().length >= 45 &&
      line.boldFraction != null && !_looksLikeMath(line.text)).toList();
    final boldBody = weightedBody.length >= 2 &&
      weightedBody.where((line) => line.boldFraction! >= .8).length * 2 >= weightedBody.length;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final text = line.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (text.length < 3 || text.length > 140 || text.split(' ').length > 18) continue;
      if (!RegExp(r'[A-Za-z\u0900-\u097F]').hasMatch(text) || _excluded.hasMatch(text)) continue;
      final isSection = isPdfSectionHeading(text);
      final number = _numbered.firstMatch(text);
      final numberDepth = number?.group(1)?.split('.').length ?? 0;
      // Do not promote fourth-level (or deeper) numbered headings.
      if (numberDepth > 3) continue;
      final phrase = number?.group(2) ?? text;
      if (_looksLikeMath(phrase)) continue;
      final ratio = typical > 0 ? line.height / typical : 1.0;
      // PDF coordinates run upwards. Overlapping glyphs are not whitespace.
      final before = i > 0 ? lines[i-1].bottom - line.top : typical;
      final after = i+1 < lines.length ? line.bottom - lines[i+1].top : typical;
      final separated = before > typical * .65 || after > typical * .65;
      final isolated = before > typical * .65 && after > typical * .35;
      final isCommon = _common.hasMatch(phrase);
      final titleLike = _looksLikeTitle(phrase);
      final subnumber = number?.group(1)?.contains('.') == true;
      if (!isSection) {
        if (RegExp(r'[.!?;]$').hasMatch(text) || _sentence.hasMatch(phrase)) continue;
        if (line.top > page.height * .96 || line.bottom < page.height * .035) continue;
      }
      final layoutHeading =
        (subnumber && (titleLike || isCommon || ratio >= 1.18) &&
          (ratio >= 1.08 || separated)) ||
        (isCommon && (separated || ratio >= 1.08)) ||
        (titleLike && ratio >= 1.15 && separated) ||
        (titleLike && ratio >= 1.35) ||
        (ratio >= 1.28 && isolated && phrase.split(' ').length <= 8);
      final weight = line.boldFraction;
      final boldHeading = weight != null && weight >= .8 &&
        phrase.split(' ').length <= 12 &&
        (before > typical * .25 || ratio >= 1.1 || subnumber);
      // Mixed inline emphasis is not a heading. Explicit unit markers remain
      // valid; very prominent regular-font titles may still be headings.
      final recognized = isSection || (weight == null || boldBody
        ? layoutHeading
        : boldHeading || (weight <= .1 && titleLike && ratio >= 1.65 && isolated));
      if (!recognized) continue;
      if (isSection) inSection = true;
      final candidateDepth = isSection ? 0 : subnumber
          ? numberDepth - 1
          : inSection
            ? (ratio >= 1.7 ? 1 : 2)
            : (ratio >= 1.55 ? 0 : ratio >= 1.25 ? 1 : 2);
      // A detected child must have a parent; never skip a hierarchy level.
      final depth = previousDepth == null ? 0
          : candidateDepth.clamp(0, previousDepth + 1).toInt();
      previousDepth = depth;
      results.add((title: text, page: page.page, depth: depth,
        left: line.left, top: line.top, right: line.right, bottom: line.bottom));
    }
  }
  return results;
}

// Preserve heading context when scanning the next background batch.
typedef PdfHeadingBatch = ({List<PdfHeadingPage> pages, bool inSection, int? previousDepth});

List<DetectedPdfHeading> detectPdfHeadingBatch(PdfHeadingBatch batch) =>
  detectPdfHeadings(batch.pages, inSection: batch.inSection, previousDepth: batch.previousDepth);
