import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/utils/youtube_lecture_query.dart';
import 'app_bottom_sheet.dart';
import 'messages.dart';

const youtubeLectureLabel = 'Find video lectures';
const youtubeLectureIcon = Icons.smart_display_rounded;
const youtubeLectureColor = Color(0xFFE53935);

class YoutubeLectureMenuRow extends StatelessWidget {
  const YoutubeLectureMenuRow({super.key, required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => AppSheetActionRow(
    icon: youtubeLectureIcon, iconColor: youtubeLectureColor,
    title: youtubeLectureLabel, onTap: onTap,
  );
}

class YoutubeSubjectButton extends StatelessWidget {
  const YoutubeSubjectButton({super.key, required this.subject});
  final String subject;
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Find subject playlists on YouTube',
    icon: const Icon(youtubeLectureIcon, color: youtubeLectureColor),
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
