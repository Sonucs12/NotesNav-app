import 'package:flutter/material.dart';
import '../../core/platform/platform_capabilities.dart';
import '../../features/focus/focus_screen.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/messages.dart';
import '../widgets/page_body.dart';
import '../widgets/ui_spacing.dart';
import '../widgets/section_card.dart';
import '../widgets/tool_illustration.dart';

class ToolsScreen extends StatelessWidget {
  const ToolsScreen({super.key, required this.onOpenPdfStudio,
    required this.onOpenWebSearch, required this.onOpenWorkspace});
  final VoidCallback onOpenPdfStudio, onOpenWebSearch, onOpenWorkspace;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Tools')),
    body: SafeArea(top: false, child: Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 664),
      child: Builder(builder: (context) {
        final capabilities = PlatformCapabilities.current;
        final items = <Widget>[

      Text('Study smarter with NotesNav', style: Theme.of(context).textTheme.titleLarge),
      Text('Create notes, find study resources and turn your conversations into PDFs.',
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant)),
      _ToolCard(kind: ToolKind.studio, title: 'PDF Studio',
        description: 'Create formatted notes, PYQs and lab manuals from JSON.',
        detail: capabilities.pdfStudio ? 'Create and preview PDFs' : 'Android only',
        onTap: capabilities.pdfStudio ? onOpenPdfStudio
          : () => showMessage(context, PlatformCapabilities.studioUnavailable)),
      _ToolCard(kind: ToolKind.search, title: 'Web Search',
        description: 'Find notes, question papers, books and syllabi from educational websites.',
        detail: 'Find study resources', onTap: onOpenWebSearch),
      _ToolCard(kind: ToolKind.workspace, title: 'Workspace',
        description: 'Organize syllabus, notes, PYQs and books by subject.',
        detail: 'Open your study collection', onTap: onOpenWorkspace),
      _ToolCard(kind: ToolKind.extension, title: 'Chat to PDF',
        description: 'Collect ChatGPT answers, diagrams and selected text into your own PDF.',
        detail: 'Browser extension · Setup guide',
        onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(
          builder: (_) => const ExtensionGuideScreen()))),
      _ToolCard(kind: ToolKind.focus, title: 'Focus Mode',
          description: 'Pause distracting apps while you study.',
          detail: capabilities.focusMode ? 'Choose apps and set a timer' : 'Android only',
          onTap: () {
            if (!capabilities.focusMode) {
              showMessage(context, PlatformCapabilities.focusUnavailable);
              return;
            }
            Navigator.of(context).push<void>(MaterialPageRoute(
              builder: (_) => const StudyFocusScreen()));
          }),
        ];
        return ListView.builder(
          padding: UiSpacing.page,
          itemCount: items.length,
          itemBuilder: (_, index) => Padding(
            padding: EdgeInsets.only(bottom: index == items.length - 1 ? 0 : UiSpacing.pageGap),
            child: items[index]),
        );
      }),
    ))),
  );
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({required this.kind, required this.title, required this.description,
    required this.detail, required this.onTap});
  final ToolKind kind;
  final String title, description, detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(clipBehavior: Clip.antiAlias, child: InkWell(onTap: onTap,
      child: Padding(padding: const EdgeInsets.all(12), child: Row(
        spacing: 12, children: [
          ExcludeSemantics(child: ToolIllustration(kind: kind)),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
            Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            Text(description, style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant, height: 1.4)),
            Text(detail, style: theme.textTheme.labelMedium?.copyWith(color: colors.primary, fontWeight: FontWeight.w600)),
          ])),
          const Icon(Icons.chevron_right, size: 20),
        ],
      )),
    ));
  }
}

class ExtensionGuideScreen extends StatelessWidget {
  const ExtensionGuideScreen({super.key});

  static final _builds = Uri.parse('https://github.com/Sonucs12/notehunt/actions');

  Future<void> _openBuilds(BuildContext context) async {
    try {
      if (await launchUrl(_builds, mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    if (context.mounted) showMessage(context, 'Could not open the browser.', error: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Chat to PDF')),
      body: SafeArea(top: false, child: PageBody(title: 'Chat to PDF', showTitle: false, children: [
        Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
            const Center(child: ToolIllustration(kind: ToolKind.extension, width: 220, height: 160)),
            Text('Turn chats into study notes', style: theme.textTheme.headlineSmall),
            const Text('Choose the useful parts of a ChatGPT conversation and generate a PDF with the NotesNav or Simple template.'),
          ],
        ))),
        const SectionCard(icon: Icons.auto_awesome_outlined, title: 'What you can do', children: [
          Text('• Collect selected answers and multiple numbered ranges.'),
          Text('• Keep supported diagrams, tables, maths and code.'),
          Text('• Reorder and edit your notes before generation.'),
          Text('• Choose fonts and page colours, then preview and download.'),
        ]),
        const SectionCard(icon: Icons.computer_outlined, title: 'Chrome on computer', children: [
          Text('Download the successful Chrome extension build and extract it. Open chrome://extensions, enable Developer mode and choose Load unpacked. Select the extracted extension folder.'),
          Text('Open ChatGPT in the browser, then open the NotesNav extension.'),
        ]),
        const SectionCard(icon: Icons.phone_android, title: 'Firefox on Android', children: [
          Text('The current Firefox build is an unsigned development package. It requires a temporary development installation using a computer; it is not yet a normal Firefox add-on installation.'),
        ]),
        SectionCard(icon: Icons.download_outlined, title: 'Installation package', children: [
          const Text('Public installation is not available yet. The current GitHub builds require access to the private repository.'),
          OutlinedButton.icon(onPressed: () => _openBuilds(context),
            icon: const Icon(Icons.open_in_new), label: const Text('Open developer builds')),
        ]),
        const SectionCard(icon: Icons.lock_outline, title: 'Privacy', children: [
          Text('Collected content is stored locally in the browser. PDF generation does not require an AI API or upload your collected chat to NotesNav.'),
        ]),
      ])),
    );
  }
}
