import 'package:flutter/material.dart';

import '../widgets/app_action_row.dart';
import '../widgets/list_row_style.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';

enum GuideTopic { notes, library, webSearch }

Future<void> openNotesNavGuide(BuildContext context, {GuideTopic? topic}) =>
    Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => GuideScreen(topic: topic),
    ));

class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key, this.topic});
  final GuideTopic? topic;

  @override
  Widget build(BuildContext context) {
    final title = switch (topic) {
      GuideTopic.notes => 'Create notes',
      GuideTopic.library => 'Library Space',
      GuideTopic.webSearch => 'Web search',
      null => 'Guide',
    };
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(top: false, child: PageBody(title: title, showTitle: false,
        children: [
          if (topic == null) ...[
            SectionCard(icon: Icons.auto_awesome_outlined, title: 'PDF Studio',
              children: [
                const _GuideText('Create your own formatted notes, PYQs and lab manuals using structured JSON.'),
                SectionCardRows(children: [
                  AppActionRow(icon: Icons.menu_book_outlined, title: 'How to create notes',
                    onTap: () => openNotesNavGuide(context, topic: GuideTopic.notes)),
                ]),
              ]),
            SectionCard(icon: Icons.folder_outlined, title: 'Library Space',
              children: [
                const _GuideText('Organize PDFs already on your device into personal folders without keeping duplicate files.'),
                SectionCardRows(children: [
                  AppActionRow(icon: Icons.menu_book_outlined, title: 'How to use Library Space',
                    onTap: () => openNotesNavGuide(context, topic: GuideTopic.library)),
                ]),
              ]),
            SectionCard(icon: Icons.travel_explore, title: 'Web search',
              children: [
                const _GuideText('Find notes, PYQs, syllabi and other study resources from public educational sources beyond NotesNav.'),
                SectionCardRows(children: [
                  AppActionRow(icon: Icons.menu_book_outlined, title: 'How to use Web search',
                    onTap: () => openNotesNavGuide(context, topic: GuideTopic.webSearch)),
                ]),
              ]),
          ] else if (topic == GuideTopic.notes) ..._notesGuide
          else if (topic == GuideTopic.webSearch) ..._webSearchGuide
          else ..._libraryGuide,
        ],
      )),
    );
  }
}

const _notesGuide = <Widget>[
  SectionCard(icon: Icons.auto_awesome_outlined, title: 'What is PDF Studio?',
    children: [
      _GuideText('PDF Studio turns **NotesNav JSON** into a formatted PDF with headings, definitions, examples, tables, diagrams and practice questions. You can create Notes, PYQs or a Lab manual.'),
      _GuideText('JSON is structured text that tells the generator how to arrange your content. You do not need to write it manually if you use an AI assistant.'),
    ]),
  SectionCard(icon: Icons.description_outlined, title: 'How to create notes',
    children: [
      _GuideStep(1, 'Open PDF Studio',
        'Go to Profile and tap **Generate Notes & PDFs**. Select the Notes tab.'),
      _GuideStep(2, 'Enter document details',
        'Enter the subject and unit. Add the branch, semester and syllabus or topics you want to cover. Use Sample to see an example.'),
      _GuideStep(3, 'Generate the JSON',
        'Tap **Copy prompt** or **Copy & open ChatGPT**. Paste the prompt in your AI chat and ask for the JSON. You can also use Claude. Review the generated notes for accuracy.'),
      _GuideStep(4, 'Paste and validate',
        'Copy the returned JSON, return to PDF Studio and tap Paste JSON. Alternatively, upload a .json file. Use the pencil to edit blocks and the format icon to tidy the JSON. Fix red errors and review yellow warnings.'),
      _GuideStep(5, 'Add figures and diagrams',
        'Open **Figures & Diagrams**. Paste or upload an image for each figure placeholder. Tap its thumbnail to preview it. You can also add an optional support page image where available.'),
      _GuideStep(6, 'Generate your PDF',
        'Use PDF Settings to adjust the available layout and content options. Tap **Generate PDF**. The app prepares figures before creating the document.'),
      _GuideStep(7, 'Preview and save',
        'Use Preview to check the result, Download to export it or Share to send it. Tap the folder icon in PDF Studio to reopen your saved PDFs.'),
    ]),
  SectionCard(icon: Icons.smart_toy_outlined, title: 'Using NotesNav MCP',
    children: [
      _GuideText('If your AI assistant has the NotesNav tools connected, tap **NotesNav MCP** to copy the tool-specific prompt. Paste it into that assistant so it can follow the NotesNav JSON instructions and validate the output.'),
      _GuideText('If you do not have the tools connected, use the normal Copy prompt option instead. AI generation is separate from PDF Studio and may require internet access.'),
    ]),
  SectionCard(icon: Icons.info_outline, title: 'Good to know',
    children: [
      _GuideText('PDF generation runs locally. Check your syllabus, facts, answers and diagrams before sharing or studying from AI-generated notes.'),
      _GuideText('Creating a PDF does not publish it to NotesNav or make it visible to other users.'),
    ]),
];

const _libraryGuide = <Widget>[
  SectionCard(icon: Icons.help_outline, title: 'Why I created Library Space',
    children: [
      _GuideText('As a student, I often collect PDFs from different sources — class notes, previous-year papers, books and files shared by friends. Over time, these files end up scattered across Downloads, messaging apps and different folders on the phone. Finding the right PDF before an exam becomes difficult.'),
      _GuideText('I wanted a way to keep all my study material organized in one place without moving the original files or making extra copies. That is why I created **Library Space**. You can arrange the same PDFs by subject, semester or purpose inside NotesNav, even if they are stored in different locations on your device.'),
      _GuideText('For example, create a 5th Semester folder with Data Mining and Artificial Intelligence subfolders. Add the PDFs you already have, then pin frequently used notes in Recent files. Next time you study, you can open NotesNav instead of searching through your phone again.'),
    ]),
  SectionCard(icon: Icons.folder_outlined, title: 'What is Library Space?',
    children: [
      _GuideText('Library Space is a personal file organizer for PDFs already on your device. Create folders and subfolders for subjects, semesters or exam preparation.'),
      _GuideText('Unlike **Offline**, which contains downloaded NotesNav material, Library Space stores file references and folder information. It does not permanently duplicate your PDFs or move the original files.'),
    ]),
  SectionCard(icon: Icons.create_new_folder_outlined, title: 'How to use Library Space',
    children: [
      _GuideStep(1, 'Open Library Space',
        'Tap the Library icon in the main app header and switch to the Library Space tab.'),
      _GuideStep(2, 'Create a folder',
        'Tap + and choose **New folder**. Enter a name and save it. Open that folder to create subfolders inside it.'),
      _GuideStep(3, 'Add your PDFs',
        'Tap + and choose **Add files** to select one or more PDFs. Choose Select folder from device to link PDFs from an existing folder, including its supported subfolders. Allow access in the Android file picker.'),
      _GuideStep(4, 'Find and open a PDF',
        'Tap a PDF to read it. Use the search icon to find files or folders. Tap a breadcrumb to return to a parent folder; Back also navigates up before leaving the library.'),
      _GuideStep(5, 'Organize your files',
        'Use the three-dot menu to rename, move, copy a reference, share, locate or remove a file. Long-press a file or folder for multi-selection and the bottom action toolbar. Use the header menu to sort or filter.'),
      _GuideStep(6, 'Pin recent files',
        'Expand Recent files in Library Space or use the card on Dashboard. Open a PDF’s three-dot menu and choose Pin to keep it at the top, or Unpin to return it to normal recent order.'),
    ]),
  SectionCard(icon: Icons.shield_outlined, title: 'Your files and privacy',
    children: [
      _GuideText('Removing a file or folder from Library Space removes its references only. Your original device files remain unchanged. Renaming or moving a reference changes its organization inside NotesNav, not in your device storage.'),
      _GuideText('The PDF reader may create a temporary copy while a linked PDF is open. If a file has moved, been deleted or lost permission, use **Locate file** to link it again.'),
      _GuideText('Guest and signed-in libraries are separate and stored locally on this device. Library Space does not sync your folders or upload your PDFs to NotesNav.'),
    ]),
];

const _webSearchGuide = <Widget>[
  SectionCard(icon: Icons.travel_explore, title: 'What is Web search?',
    children: [
      _GuideText('I created Web search so students can spend less time visiting different websites to find a useful PDF. It searches an index of public educational resources, including material from outside NotesNav.'),
      _GuideText('Find **notes, PYQs, syllabi and books**, including general subject notes from educational websites, public GitHub repositories and verified downloadable Google Drive links. Reviewed student-shared links may also appear.'),
      _GuideText('Unlike **Search notes**, which searches NotesNav material across courses, Web search looks for resources from external sources. It is not a search of the entire internet.'),
    ]),
  SectionCard(icon: Icons.search, title: 'How to use Web search',
    children: [
      _GuideStep(1, 'Open Web search',
        'Tap the globe search icon in the main app header. You can also tap Web search from the Search notes page to use the same query.'),
      _GuideStep(2, 'Search for a subject or PDF',
        'Type what you need, such as BEU CSE 5th sem PYQ, DBMS notes, Python handwritten notes or GATE CSE syllabus. Include the university, semester or year when relevant. Results update when you stop typing.'),
      _GuideStep(3, 'Choose a category',
        'Tap or swipe between **All, PDFs, PYQs, Syllabus, Notes, Books and Official**. The tabs group results by content, not by website. The numbers show how many results are available in each category.'),
      _GuideStep(4, 'Read or open a resource',
        'Tap a PDF to read it in NotesNav. Tap a web page to visit the original website. Long-press a PDF to see file details, the source and sharing or download options.'),
      _GuideStep(5, 'Save for offline study',
        'Tap the download icon, or choose **Save to library** from the menu in Recent PDFs. Saved files appear in Offline Library under Web resources. You can pause or resume an active download.'),
      _GuideStep(6, 'Continue your search',
        'Your latest Web search input, results and selected category are restored when you reopen the search. Recent searches store your search text, while Recent PDFs keeps documents you have opened. Use the clear icon to start a new search.'),
    ]),
  SectionCard(icon: Icons.language, title: 'Where do the results come from?',
    children: [
      _GuideText('Results can include university websites, educational creators such as CodeWithHarry and Apna College, public GitHub notes and downloadable files shared on Google Drive. Authorized LinkedIn submissions may appear as links to posts, not direct PDFs.'),
      _GuideText('Check the source label. **General subject notes** may help with your course even when they were not written for BEU or SBTE. Use Official for official sources and compare material with your syllabus.'),
      _GuideText('Only accessible public links are intended for indexing. NotesNav does not unlock paid, private or restricted documents. If a website removes a file or changes access, the link may stop working.'),
    ]),
  SectionCard(icon: Icons.info_outline, title: 'Internet and storage',
    children: [
      _GuideText('The search index is refreshed periodically. Previously cached results can be shown locally, but opening an uncached PDF or website requires internet. Save a PDF to Offline Library if you want to read it later without internet.'),
      _GuideText('Search history and the last Web search state are stored on your device for your account. External sources may have their own access rules.'),
    ]),
];

class _GuideStep extends StatelessWidget {
  const _GuideStep(this.number, this.title, this.description);
  final int number;
  final String title, description;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
      CircleAvatar(radius: 14, backgroundColor: colors.primaryContainer,
        foregroundColor: colors.onPrimaryContainer,
        child: Text('$number', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
        Text(title, style: materialListTitleStyle(context)),
        _GuideText(description),
      ])),
    ]);
  }
}

class _GuideText extends StatelessWidget {
  const _GuideText(this.content);
  final String content;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final parts = content.split('**');
    return Text.rich(TextSpan(children: [
      for (var i = 0; i < parts.length; i++)
        TextSpan(text: parts[i], style: i.isOdd ? TextStyle(
          fontWeight: FontWeight.w600, color: theme.colorScheme.onSurface) : null),
    ]), style: theme.textTheme.bodyMedium?.copyWith(height: 1.4));
  }
}
