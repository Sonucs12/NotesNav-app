/// Shared by the preview, clipboard, external chat and MCP actions.
String studioMarkdownPrompt(Map<String, String> form, {required bool mcp, String session = ''}) {
  String field(String key) => (form[key] ?? '').trim().replaceAll(RegExp(r'[\r\n]+'), ' ');
  final topics = form['syllabus']?.trim() ?? '';
  final header = [
    '---',
    'subject: ${field("subject")}',
    'code: ${field("code")}',
    'unit: ${field("unit")}',
    'title: ${field("title")}',
    'semester: ${field("semester")}',
    'session: ${session.trim().replaceAll(RegExp(r'[\r\n]+'), ' ')}',
    'branch: ${field("branch")}',
    'university: ${field("university")}',
    'topicsCovered: ',
    '---',
  ].join('\n');
  return [
    if (mcp) 'Use NotesNav MCP. Call get_markdown_prompt first. Validate the complete raw Markdown with validate_markdown, fix errors and review warnings before returning it.',
    'Write clear exam notes as one raw Markdown document for NotesNav PDF Studio. Use real line breaks and ordinary LaTeX backslashes. Omit JSON, outer code fences and introductory chat.',
    'Begin with the following banner. Preserve supplied values. Add a descriptive unit title and comma-separated topicsCovered. Leave unknown details blank.',
    header,
    if (topics.isNotEmpty) 'Cover this syllabus in order:\n$topics',
    'Use ## for searchable topic headings. NotesNav adds YouTube search links automatically. Use ### for subtopics and #### for short labels. Do not add video cards.',
    'Use short explanations, **bold** keywords, examples and numbered steps. Include diagrams and worked solutions where useful. Do not invent previous-year questions.',
    'Open each special block on a new line with ~~~ and the tag, close it with ~~~ on its own line, and put the heading above it. Adapt the following syntax to the subject.',
    r'''~~~definition
Write the definition here.
- First key point
- Second key point
~~~

~~~label
Worked example
~~~

~~~formula Formula title
y = mx + c
\textbf{Where,}
\mathbf{m} = \text{slope}
\mathbf{c} = \text{intercept}
~~~

~~~examPoint
- A concise fact to remember
~~~''',
    r'Use $x$ inline and $$ on separate lines around display equations. For multi-step derivations use \begin{aligned} with \\ between rows and \end{aligned}.',
    r'Inside a formula fence, put each equation or explanation on its own line with raw LaTeX (no $ or $$). Use \textbf{Where,} for the bold label, \mathbf{x_{old}} or \boldsymbol{\alpha} for bold symbols, and \text{current point} for ordinary words. Keep matrix, aligned and cases environments together; use \frac{a}{b} for fractions.',
    'Use pipe tables with a separator row and ~~~python or another language for code. For diagrams, circuits and algorithms use ~~~svg Optional caption followed by one complete self-contained static SVG. PNG, JPEG or WebP data images also work. Avoid remote images, scripts and Mermaid.',
    if (mcp) 'If a PDF is requested, use get_pdf_engine and render notes.md with --mode notes.',
  ].join('\n\n');
}
