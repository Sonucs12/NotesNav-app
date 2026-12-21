import '../../widgets/app_icons.dart';
import 'package:flutter/material.dart';

import 'onboarding_graphics.dart';

typedef IntroFeature = ({String title, String accent, String description,
  IconData? center, List<TourFeature> features});

const _blue = Color(0xFF6398F5);
const _teal = Color(0xFF26BFAF);
const _purple = Color(0xFF9A83EE);
const _gold = Color(0xFFD5A83E);
const _rose = Color(0xFFE37891);

const List<IntroFeature> introFeatures = [
  (title: 'Welcome to', accent: 'NotesNav',
    description: 'Your study companion for Bihar Engineering University (BEU) and SBTE Bihar students. Access notes, PYQs, quizzes and more.',
    center: null, features: [
      TourFeature(Icons.menu_book_rounded, 'Notes', _blue),
      TourFeature(Icons.picture_as_pdf_rounded, 'PYQs', _rose),
      TourFeature(Icons.quiz_rounded, 'Quizzes', _purple),
      TourFeature(AppIcons.download, 'Offline', _teal),
      TourFeature(Icons.school_rounded, 'Study', _gold),
    ]),
  (title: 'Find the right', accent: 'Study material',
    description: 'Choose your university, branch and semester. Find subject-wise notes and PYQs, or search for a specific topic.',
    center: Icons.menu_book_rounded, features: [
      TourFeature(Icons.account_balance_rounded, 'University', _blue),
      TourFeature(Icons.calendar_month_rounded, 'Semester', _gold),
      TourFeature(Icons.search_rounded, 'Quick search', _teal),
      TourFeature(Icons.picture_as_pdf_rounded, 'PYQs', _rose),
      TourFeature(Icons.layers_rounded, 'Subjects', _purple),
    ]),
  (title: 'Practice today.', accent: 'Improve tomorrow.',
    description: 'Try timed Strict Mode or learn with instant feedback in Fun Mode. Review your answers, scores and recent attempts.',
    center: Icons.quiz_rounded, features: [
      TourFeature(Icons.timer_rounded, 'Strict mode', _gold),
      TourFeature(Icons.sentiment_very_satisfied_rounded, 'Fun mode', _teal),
      TourFeature(Icons.check_circle_rounded, 'Answers', _blue),
      TourFeature(Icons.bar_chart_rounded, 'Scores', _purple),
      TourFeature(Icons.history_rounded, 'History', _rose),
    ]),
  (title: 'Keep studying', accent: 'Even offline',
    description: 'Read downloaded notes offline. Organize your device PDFs into folders in Library Space without storing duplicate files. Sign in to access purchased notes.',
    center: Icons.folder_rounded, features: [
      TourFeature(AppIcons.download, 'Save PDF', _teal),
      TourFeature(Icons.wifi_off_rounded, 'Offline', _blue),
      TourFeature(Icons.library_books_rounded, 'Library', _purple),
      TourFeature(Icons.folder_copy_rounded, 'Library Space', _gold),
      TourFeature(Icons.lock_outline_rounded, 'Purchases', _gold),
      TourFeature(Icons.picture_as_pdf_rounded, 'Read PDF', _rose),
    ]),
  (title: 'Tools for', accent: 'Your study day',
    description: 'Use Web Search to find study resources, follow official notices, create PDFs in PDF Studio and stay focused while your grove grows.',
    center: Icons.widgets_rounded, features: [
      TourFeature(Icons.travel_explore_rounded, 'Web Search', _blue),
      TourFeature(Icons.notifications_active_rounded, 'Notices', _gold),
      TourFeature(Icons.timer_rounded, 'Focus Mode', _teal),
      TourFeature(Icons.forest_rounded, 'My grove', _teal),
      TourFeature(Icons.auto_awesome_rounded, 'PDF Studio', _purple),
      TourFeature(Icons.picture_as_pdf_rounded, 'Chat to PDF', _rose),
    ]),
  (title: 'Your account.', accent: 'Your study space',
    description: 'Sign in with Google or email to access unlocked notes and your profile.',
    center: null, features: [
      TourFeature(Icons.person_rounded, 'Profile', _blue),
      TourFeature(Icons.verified_user_rounded, 'Account', _teal),
      TourFeature(Icons.workspace_premium_rounded, 'Purchases', _gold),
    ]),
  (title: 'Make it', accent: 'Your course',
    description: 'Choose your course details to see relevant notes and quizzes. You can change them in Profile anytime.',
    center: Icons.school_rounded, features: [
      TourFeature(Icons.account_balance_rounded, 'University', _blue),
      TourFeature(Icons.account_tree_rounded, 'Branch', _purple),
      TourFeature(Icons.calendar_month_rounded, 'Semester', _gold),
    ]),
];
