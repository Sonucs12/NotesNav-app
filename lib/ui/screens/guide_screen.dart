import 'package:flutter/material.dart';

import '../widgets/app_action_row.dart';
import '../widgets/list_row_style.dart';
import '../widgets/page_body.dart';
import '../widgets/reading_paragraph.dart';
import '../widgets/section_card.dart';

enum GuideTopic {
  notes('PDF Studio', 'How to create notes', Icons.auto_awesome_outlined,
    'Turn **structured JSON** into formatted notes, PYQs and lab manuals.'),
  library('Library Space', 'How to use Library Space', Icons.folder_outlined,
    'Group PDFs on your phone into **subject folders** without making extra copies.'),
  webSearch('Web search', 'How to use Web search', Icons.travel_explore,
    'Find **question papers, syllabi and books** from public sources and save PDFs for revision.'),
  notices('Official notices', 'How to use Official notices', Icons.notifications_outlined,
    'Check **exam dates, scholarships and recruitment updates**. Choose which sources can send alerts.'),
  focus('Focus Mode', 'How to use Focus Mode', Icons.timer_outlined,
    'Pause distracting apps on Android, track **study time** and grow your grove.');

  const GuideTopic(this.title, this.link, this.icon, this.summary);
  final String title, link, summary;
  final IconData icon;
}

class GuideLink extends StatelessWidget {
  const GuideLink(this.topic, {super.key, this.icon});
  final GuideTopic topic;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => AppActionRow(
    icon: icon ?? topic.icon, title: topic.link,
    onTap: () => openNotesNavGuide(context, topic: topic),
  );
}

Future<void> openNotesNavGuide(BuildContext context, {GuideTopic? topic}) =>
    Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => GuideScreen(topic: topic),
    ));

class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key, this.topic});
  final GuideTopic? topic;

  @override
  Widget build(BuildContext context) {
    final title = topic == GuideTopic.notes ? 'Create notes' : topic?.title ?? 'Guide';
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(top: false, child: PageBody(title: title, showTitle: false,
        children: [
          if (topic == null)
            for (final entry in GuideTopic.values)
              SectionCard(icon: entry.icon, title: entry.title, children: [
                ReadingParagraph(entry.summary),
                SectionCardRows(children: [GuideLink(entry, icon: Icons.menu_book_outlined)]),
              ])
          else ...(switch (topic!) {
            GuideTopic.notes => _notesGuide,
            GuideTopic.library => _libraryGuide,
            GuideTopic.webSearch => _webSearchGuide,
            GuideTopic.notices => _noticesGuide,
            GuideTopic.focus => _focusGuide,
          }),
        ],
      )),
    );
  }
}

const _notesGuide = <Widget>[
  SectionCard(icon: Icons.auto_awesome_outlined, title: 'What is PDF Studio?',
    children: [
      ReadingParagraph('PDF Studio turns **NotesNav JSON** into a formatted PDF with headings, definitions, examples, tables, diagrams and practice questions. You can create Notes, PYQs or a Lab manual.'),
      ReadingParagraph('JSON is structured text that tells the generator how to arrange your content. You do not need to write it manually if you use an AI assistant.'),
    ]),
  SectionCard(icon: Icons.description_outlined, title: 'How to create notes',
    children: [
      GuideStep(1, 'Open PDF Studio',
        'Open **Tools** in the top bar, choose **PDF Studio** and select the Notes tab.'),
      GuideStep(2, 'Enter document details',
        'Enter the subject and unit. Add the branch, semester and syllabus or topics you want to cover. Use Sample to see an example.'),
      GuideStep(3, 'Generate the JSON',
        'Tap **Copy prompt** or **Copy & open ChatGPT**. Paste the prompt in your AI chat and ask for the JSON. You can also use Claude. Review the generated notes for accuracy.'),
      GuideStep(4, 'Paste and validate',
        'Copy the returned JSON, return to PDF Studio and tap **Paste JSON**. Alternatively, upload a .json file. Use the pencil to edit blocks and the format icon to tidy the JSON. Fix red errors and review yellow warnings.'),
      GuideStep(5, 'Add figures and diagrams',
        'Open **Figures & Diagrams**. Paste or upload an image for each figure placeholder. Tap its thumbnail to preview it. You can also add an optional support page image where available.'),
      GuideStep(6, 'Generate your PDF',
        'Use PDF Settings to adjust the available layout and content options. Tap **Generate PDF**. The app prepares figures before creating the document.'),
      GuideStep(7, 'Preview and save',
        'Use **Preview** to check the result, **Download** to export it or **Share** to send it. Tap the folder icon in PDF Studio to reopen your saved PDFs.'),
    ]),
  SectionCard(icon: Icons.smart_toy_outlined, title: 'Using NotesNav MCP',
    children: [
      ReadingParagraph('If your AI assistant has the NotesNav tools connected, tap **NotesNav MCP** to copy the tool-specific prompt. Paste it into that assistant so it can follow the NotesNav JSON instructions and validate the output.'),
      ReadingParagraph('If you do not have the tools connected, use the normal Copy prompt option instead. AI generation is separate from PDF Studio and may require internet access.'),
    ]),
  SectionCard(icon: Icons.info_outline, title: 'Good to know',
    children: [
      ReadingParagraph('PDF generation runs **on your device**. Check your syllabus, facts, answers and diagrams before sharing or studying from AI-generated notes.'),
      ReadingParagraph('Creating a PDF does not publish it to NotesNav or make it visible to other users.'),
    ]),
];

const _libraryGuide = <Widget>[
  SectionCard(icon: Icons.help_outline, title: 'Why I created Library Space',
    children: [
      ReadingParagraph('As a student, I often collect PDFs from different sources — class notes, previous-year papers, books and files shared by friends. Over time, these files end up scattered across Downloads, messaging apps and different folders on the phone. Finding the right PDF before an exam becomes difficult.'),
      ReadingParagraph('I wanted a way to keep all my study material organized in one place without moving the original files or making extra copies. That is why I created **Library Space**. You can arrange the same PDFs by subject, semester or purpose inside NotesNav, even if they are stored in different locations on your device.'),
      ReadingParagraph('For example, create a **5th Semester** folder with Data Mining and Artificial Intelligence subfolders. Add the PDFs you already have, then pin frequently used notes in Recent files. Next time you study, you can open NotesNav instead of searching through your phone again.'),
    ]),
  SectionCard(icon: Icons.folder_outlined, title: 'What is Library Space?',
    children: [
      ReadingParagraph('Library Space is a personal file organizer for PDFs already on your device. Create folders and subfolders for subjects, semesters or exam preparation.'),
      ReadingParagraph('Unlike **Offline**, which contains downloaded NotesNav material, Library Space stores file references and folder information. It does not permanently duplicate your PDFs or move the original files.'),
    ]),
  SectionCard(icon: Icons.create_new_folder_outlined, title: 'How to use Library Space',
    children: [
      GuideStep(1, 'Open Library Space',
        'Tap the Library icon in the main app header and switch to the Library Space tab.'),
      GuideStep(2, 'Create a folder',
        'Tap + and choose **New folder**. Enter a name and save it. Open that folder to create subfolders inside it.'),
      GuideStep(3, 'Add your PDFs',
        'Tap + and choose **Add files** to select one or more PDFs. Choose Select folder from device to link PDFs from an existing folder, including its supported subfolders. Allow access in the Android file picker.'),
      GuideStep(4, 'Find and open a PDF',
        'Tap a PDF to read it. Use the search icon to find files or folders. Tap a breadcrumb to return to a parent folder; Back also navigates up before leaving the library.'),
      GuideStep(5, 'Organize your files',
        'Use the three-dot menu to rename, move, copy a reference, share, locate or remove a file. Long-press a file or folder for multi-selection and the bottom action toolbar. Use the header menu to sort or filter.'),
      GuideStep(6, 'Pin recent files',
        'Expand Recent files in Library Space or use the card on Dashboard. Open a PDF’s three-dot menu and choose Pin to keep it at the top, or Unpin to return it to normal recent order.'),
    ]),
  SectionCard(icon: Icons.shield_outlined, title: 'Your files and privacy',
    children: [
      ReadingParagraph('Removing a file or folder from Library Space removes its references only. Your **original device files remain unchanged**. Renaming or moving a reference changes its organization inside NotesNav, not in your device storage.'),
      ReadingParagraph('The PDF reader may create a temporary copy while a linked PDF is open. If a file has moved, been deleted or lost permission, use **Locate file** to link it again.'),
      ReadingParagraph('Guest and signed-in libraries are separate and stored locally on this device. Library Space does not sync your folders or upload your PDFs to NotesNav.'),
    ]),
];

const _webSearchGuide = <Widget>[
  SectionCard(icon: Icons.travel_explore, title: 'What is Web search?', children: [
    ReadingParagraph('Looking for a past paper that you cannot find in My Notes? **Web search** looks through a list of public study resources collected by NotesNav. **Search notes** looks through the NotesNav collection.'),
    ReadingParagraph('NotesNav updates the web index periodically. A newly uploaded file may take time to appear.'),
  ]),
  SectionCard(icon: Icons.search, title: 'Find a paper and save it', children: [
    GuideStep(1, 'Open Web search',
      'Tap the **globe** in the top bar or open **Tools → Web Search**.'),
    GuideStep(2, 'Search for a subject or PDF',
      'Try **BEU CSE 5th sem Data Mining PYQ**. Pause after typing to see results. Add an exam year to narrow the list. If nothing matches, remove the year or use the full subject name.'),
    GuideStep(3, 'Choose a category',
      'Tap or swipe to **PYQs** for question papers. The other tabs are All, Notes, Syllabus, Books and Official. Each number shows how many results match that tab.'),
    GuideStep(4, 'Read or open a resource',
      'Tap a PDF to read it, or open a web result on its original site. Check the **university, subject code and year** on the first page before you start solving the paper.'),
    GuideStep(5, 'Save for offline study',
      'Tap the **download icon**. You can also choose **Save to library** from the menu in Recent PDFs. Once the download finishes, open **Offline Library** to read it without internet.'),
  ]),
  SectionCard(icon: Icons.language, title: 'Where do the results come from?', children: [
    ReadingParagraph('Results can include university sites, educator pages, public GitHub notes and Google Drive files. Choose **Official** to narrow results to official sources.'),
    ReadingParagraph('**General subject notes** may explain a topic well even if the course is different. Compare the topics with your syllabus before relying on them for an exam.'),
    ReadingParagraph('If a file requires permission or has moved, try the **original source** or another result. NotesNav cannot grant access to private files.'),
  ]),
  SectionCard(icon: Icons.history, title: 'Continue where you left off', children: [
    ReadingParagraph('Use **Recent searches** to repeat a search or **Recent PDFs** to reopen a document. Opening a file does not guarantee it will be available offline.'),
    ReadingParagraph('NotesNav remembers your last query, results and tab on this device. Use the **clear icon** to start again. New websites and files need an internet connection.'),
  ]),
];

const _noticesGuide = <Widget>[
  SectionCard(icon: Icons.notifications_outlined, title: 'What are Official notices?', children: [
    ReadingParagraph('The **Official notices** inbox brings recent announcements from several public sites together. Use it to check a revised timetable, a scholarship deadline or a recruitment update.'),
    ReadingParagraph('The inbox keeps **up to five notices per source**. For older announcements, check the issuing organization’s website.'),
  ]),
  SectionCard(icon: Icons.event_note_outlined, title: 'Check an announcement', children: [
    GuideStep(1, 'Open the inbox',
      'Go to **Profile → Your Dashboard** and tap the **bell**. The badge counts unread notices.'),
    GuideStep(2, 'Choose a source',
      'Use **All** for a combined list, or swipe the source row to find BEU, SBTE, GATE, ISRO, BHEL, DRDO, BARC or Scholarships.'),
    GuideStep(3, 'Find the right notice',
      'For a diploma exam, choose **SBTE**, tap **Search** and enter your semester or a word such as “timetable”. Clear the search if the notice is missing.'),
    GuideStep(4, 'Check the date and details',
      'Tap the title to open the PDF or official page. **First seen** means the day NotesNav found the item. A **deadline** is the last date to act. Check the original notice for eligibility, dates and corrections.'),
    GuideStep(5, 'Keep track of changes',
      'Opening a notice marks it as read. Use **Mark all as read** to clear the badge. A corrected notice can appear as **Revised** and unread again.'),
  ]),
  SectionCard(icon: Icons.notifications_active_outlined, title: 'Choose your alerts', children: [
    ReadingParagraph('Open **Settings → Notifications**, turn on the sources you want and allow Android notifications. For example, enable **BEU** and **GATE** to follow both. Turning off an alert leaves the source available in the inbox.'),
    ReadingParagraph('If alerts are missing, check **Android notification settings** and your connection. Tap an alert to open the inbox, or **pull down** there to refresh the saved list.'),
  ]),
  SectionCard(icon: Icons.schedule, title: 'When are notices checked?', children: [
    ReadingParagraph('Checks are scheduled from **8 am to 11 pm IST**. BEU is checked every five minutes and other sources hourly. Pulling down fetches the latest NotesNav list without starting a new website check.'),
    ReadingParagraph('The last saved list is available **offline**. New files need internet. Website changes, network delays and Android battery settings can delay alerts. For a deadline, confirm directly with the official source.'),
  ]),
];

const _focusGuide = <Widget>[
  SectionCard(icon: Icons.timer_outlined, title: 'What is Focus Mode?', children: [
    ReadingParagraph('Use **Focus Mode** on Android to keep distracting apps out of a study session. You can still read notes or solve questions while the timer runs.'),
    ReadingParagraph('For example, choose **Instagram** and **Snapchat**, then set a 25-minute timer. If you open either app during focus, NotesNav sends you back to the Android Home screen.'),
  ]),
  SectionCard(icon: Icons.play_circle_outline, title: 'Start your first session', children: [
    GuideStep(1, 'Open Focus Mode',
      'Tap **Tools → Focus Mode**. If you see **Review access**, read the explanation and enable NotesNav Focus Mode in Android Accessibility settings. This lets NotesNav detect when a selected app opens.'),
    GuideStep(2, 'Choose apps to pause',
      'Swipe the **Apps to pause** row and tap each app you want to block. Tap it again to deselect it. Leave any app you need for studying available.'),
    GuideStep(3, 'Set your study time',
      'Choose a preset or drag the **round handle** along the dial. Use **+** or **−** for one-minute adjustments. You can set a timer from **1 minute to 5 hours**.'),
    GuideStep(4, 'Begin studying',
      'Tap **Start focus**. The ring shows your progress and the clock shows time left. Open the gear and turn on **Countdown notification** to see the timer while reading a PDF.'),
  ]),
  SectionCard(icon: Icons.tune, title: 'Choose how to focus', children: [
    ReadingParagraph('**Regular focus** lets you tap an individual app pill to take a two-minute break (when more than two minutes remain) or release that app. The main timer continues. Tap **Resume now** to restore that app’s restrictions before its break ends. When the break ends, the app is restricted again, even if it is still open.'),
    ReadingParagraph('**Strict focus mode** removes breaks and early stop for timers you start yourself. Turn it on, tap **Start strict focus** and confirm with your phone lock. To release a selected app in an emergency, tap its pill and authenticate. Ending early weakens the growing tree.'),
    ReadingParagraph('**Set daily schedule** starts a session at your chosen time each day. Select the apps and duration first. You can update or remove the schedule from Focus Mode.'),
  ]),
  SectionCard(icon: Icons.donut_large_rounded, title: 'Understand your daily totals', children: [
    ReadingParagraph('**Study time** shows elapsed focus timer time. Grove growth pauses during app breaks. **Blocked today** counts attempts, so opening one paused app three times can add three blocks while showing just one app icon.'),
    ReadingParagraph('Choose **Enable usage access** to see estimated screen time. The time next to a blocked app is its total use today, including time outside focus. These totals stay on your device.'),
  ]),
  SectionCard(icon: Icons.forest_outlined, title: 'Grow and care for your trees', children: [
    ReadingParagraph('Every eligible focus minute grows your current oak. At **300 minutes**, it matures and a new seedling begins. Breaks pause growth and slightly dry the leaves; leaving early lowers health without removing earned growth or mature trees. With usage access, at most **1 hour of social use** in a day earns care supplies.'),
    ReadingParagraph('Open **My grove** to see growth, canopy health and available care supplies. Swipe up for details or down for a wider landscape. Use **Water** or **Nutrients** to restore health when supplies are available.'),
    ReadingParagraph('Your grove is saved **on this device**. Clearing app data or uninstalling NotesNav removes it.'),
  ]),
];

class GuideStep extends StatelessWidget {
  const GuideStep(this.number, this.title, this.description, {super.key});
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
        Text(title, style: materialListTitleStyle(context).copyWith(fontWeight: FontWeight.w600)),
        ReadingParagraph(description),
      ])),
    ]);
  }
}
