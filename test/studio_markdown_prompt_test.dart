import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/pdf_studio/services/studio_markdown_prompt.dart';

void main() {
  const form = {'subject': 'Linear Algebra', 'unit': '6', 'semester': '5',
    'branch': 'CSE', 'syllabus': 'Least squares\nRegression'};
  test('Markdown prompt preserves details and raw maths without MCP', () {
    final prompt = studioMarkdownPrompt(form, mcp: false, session: '2024-28');
    for (final part in ['---\nsubject: Linear Algebra', 'unit: 6', 'session: 2024-28',
      'semester: 5', 'branch: CSE', 'Least squares\nRegression', '~~~definition',
      '~~~examPoint', '~~~label', '~~~formula', r'\begin{aligned}', r'$$', '~~~svg Optional caption', r'\textbf{Where,}', r'\mathbf{x_{old}}', r'\boldsymbol{\alpha}', r'\text{current point}', r'no $ or $$', 'Avoid remote images, scripts and Mermaid']) {
      expect(prompt, contains(part));
    }
    expect(prompt, isNot(contains('validate_markdown')));
  });
  test('MCP uses the raw Markdown workflow', () {
    final prompt = studioMarkdownPrompt(form, mcp: true);
    for (final tool in ['get_markdown_prompt', 'validate_markdown', 'get_pdf_engine', '--mode notes']) {
      expect(prompt, contains(tool));
    }
    expect(prompt, isNot(contains('validate_flexible')));
  });
}
