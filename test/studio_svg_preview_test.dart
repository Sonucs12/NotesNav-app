import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/pdf_studio/widgets/studio_figure_assets.dart';
import 'package:notesnav_app/features/pdf_studio/models/studio_models.dart';

void main() {
  const svg = '<svg xmlns="http://www.w3.org/2000/svg" width="340" height="160" '
      'viewBox="0 0 340 160"><text x="10" y="30">Sales ₹5000 — Q1 · Q2</text></svg>';
  final encoded = 'data:image/svg+xml;base64,' + base64Encode(utf8.encode(svg));
  final escaped = 'data:image/svg+xml,' + Uri.encodeComponent(svg);

  test('embedded SVGs use UTF-8 with or without charset', () {
    final cache = StudioThumbnailCache();
    for (final source in [encoded, escaped,
      encoded.replaceFirst(';base64', ';charset=utf-8;base64')]) {
      final result = cache.decode(source);
      expect(result.svg, svg);
      expect(result.bytes, isNull);
      expect(identical(cache.decode(source).svg, result.svg), isTrue);
    }
  });

  test('embedded figures keep original sources for PDF generation', () {
    final json = jsonEncode({'sections': [{'heading': 'OLAP', 'blocks': [
      {'type': 'image', 'src': encoded, 'caption': 'Sales cube'},
      {'type': 'image', 'src': escaped, 'caption': 'Roll-up'},
    ]}]});
    final figures = detectStudioFigures(json, StudioMode.notes);
    expect(figures.length, 2);
    expect(resolveStudioFigure(figures[0].source, {}), encoded);
    expect(resolveStudioFigure(figures[1].source, {}), escaped);
  });

  testWidgets('Unicode SVG uses shared preview rather than broken-image fallback', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
      StudioFigureThumbnail(source: encoded, title: 'Sales cube',
        cache: StudioThumbnailCache()))));
    expect(find.byType(SvgPicture), findsOneWidget);
    expect(find.byIcon(Icons.broken_image_outlined), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  test('Markdown notes list their embedded diagrams and keep them read-only', () {
    const svg = '<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"><rect width="10" height="10"/></svg>';
    final md = '---\nsubject: DE\n---\n\n## Logic gates\n\n~~~svg AND gate\n$svg\n~~~\n\n'
        '~~~python\nprint("<svg>")\n~~~\n\n### Bus\n\n$svg\n\n![Photo](data:image/png;base64,AAAA)\n';
    final figures = detectStudioFigures(md, StudioMode.notes);
    expect(figures.map((f) => f.caption), ['AND gate', 'Figure 2', 'Photo']);
    expect(figures.map((f) => f.section), ['Logic gates', 'Bus', 'Bus']);
    expect(figures.every((f) => f.embedded), isTrue);
    expect(resolveStudioFigure(figures.first.source, {}), svg);
    expect(detectStudioFigures('# Notes\n\nNo diagrams here.', StudioMode.notes), isEmpty);
  });
}
