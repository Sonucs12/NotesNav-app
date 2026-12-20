import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../models/note_models.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/utils/youtube_lecture_query.dart';
import 'app_bottom_sheet.dart';
import 'messages.dart';

const youtubeLectureLabel = 'Find video lectures';
const youtubeLectureIcon = Icons.smart_display_rounded;
const youtubeLectureColor = Color(0xFFFF0000);

bool canShowYoutubeLectures(PdfNote note) {
  final id = note.id;
  return id.isNotEmpty && !id.startsWith('web-') && !id.startsWith('studio-') &&
      !id.startsWith('library-') && note.subjectId != 'external-web' &&
      note.subjectName?.trim().toLowerCase() != 'web resources';
}

class YoutubeLogo extends StatelessWidget {
  const YoutubeLogo({super.key, this.size = 24});
  final double size;
  static const _svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 17"><path fill="#FF0000" d="M23.5 2.65A3 3 0 0 0 21.4.53C19.52 0 12 0 12 0S4.48 0 2.6.53A3 3 0 0 0 .5 2.65C0 4.54 0 8.5 0 8.5s0 3.96.5 5.85a3 3 0 0 0 2.1 2.12C4.48 17 12 17 12 17s7.52 0 9.4-.53a3 3 0 0 0 2.1-2.12c.5-1.89.5-5.85.5-5.85s0-3.96-.5-5.85Z"/><path fill="white" d="M9.6 4.8v7.4l6.3-3.7z"/></svg>';
  @override
  Widget build(BuildContext context) => SizedBox.square(dimension: size,
    child: SvgPicture.string(_svg, fit: BoxFit.contain));
}

class YoutubeLectureMenuRow extends StatelessWidget {
  const YoutubeLectureMenuRow({super.key, required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => AppSheetActionRow(
    icon: youtubeLectureIcon, leadingWidget: const YoutubeLogo(),
    title: youtubeLectureLabel, onTap: onTap,
  );
}

class YoutubeSubjectButton extends StatelessWidget {
  const YoutubeSubjectButton({super.key, required this.subject});
  final String subject;
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Find subject playlists on YouTube',
    icon: const YoutubeLogo(),
    onPressed: () => openYoutubeLectures(context, subject: subject, fullCourse: true),
  );
}

Future<void> openYoutubeLectures(BuildContext context, {String title = '',
    String? subject, bool isPyq = false, bool fullCourse = false}) async {
  final uri = youtubeLectureUrl(title: title, subject: subject,
    isPyq: isPyq, fullCourse: fullCourse);
  if (uri == null) {
    if (context.mounted) showMessage(context, 'No subject or topic available for this PDF.', error: true);
    return;
  }
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } catch (_) {}
  if (context.mounted) showMessage(context, 'Could not open YouTube. Check your browser.', error: true);
}
