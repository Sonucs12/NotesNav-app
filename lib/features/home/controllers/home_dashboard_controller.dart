import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import '../../../models/note_models.dart';
import '../../../services/notes_repository.dart';
import '../../../services/offline_pdf_service.dart';
import '../../../ui/screens/dashboard_screen.dart';
import '../../library_space/library_recent_files_card.dart';
import '../../library_space/library_store.dart';
import '../../reading_progress/continue_reading.dart';
import '../widgets/recent_notes_card.dart';

/// Retains the dashboard widget until its visible inputs change.
class HomeDashboardController {
  String? _dashboardName, _dashboardUniversity;
  Set<String>? _dashboardPurchased, _dashboardOffline;
  OfflinePdfService? _dashboardService;
  bool? _dashboardSignedIn;
  DashboardScreen? _dashboard;
  DashboardScreen build({
    required String name, required String university, required bool signedIn,
    required Set<String> purchasedIds, required Set<String> offlineIds,
    required OfflinePdfService service, required NotesRepository repo,
    required VoidCallback onOpenNotes, required VoidCallback onOpenQuizzes,
    required VoidCallback onOpenFocus, required VoidCallback onOpenStudio,
    required bool Function(PdfNote) isUnlocked,
    required void Function(PdfNote, {VoidCallback? onOpened}) onOpenNote,
    required Future<void> Function(PdfNote) onToggleOffline,
    required ValueListenable<ReadingResume?> continueReading,
    required ValueListenable<List<LibraryEntry>> recentFiles,
    required Future<void> Function(LibraryEntry) onOpenRecent,
    required Future<void> Function(LibraryEntry) onRecentOptions,
  }) {
    if (_dashboardName != name || _dashboardUniversity != university || _dashboard == null ||
        !identical(_dashboardPurchased, purchasedIds) || !identical(_dashboardOffline, offlineIds) || !identical(_dashboardService, service) ||
        _dashboardSignedIn != signedIn) {
      _dashboardName = name;
      _dashboardUniversity = university;
      _dashboardPurchased = purchasedIds;
      _dashboardOffline = offlineIds;
      _dashboardService = service;
      _dashboardSignedIn = signedIn;
      _dashboard = DashboardScreen(name: name, university: university,
        onOpenMyNotes: onOpenNotes, onOpenQuizzes: onOpenQuizzes,
        onOpenFocus: onOpenFocus, onOpenStudio: onOpenStudio,
        reading: continueReading, onContinueReading: (resume) => unawaited(onOpenRecent(resume.entry)),
        recentNotes: !signedIn ? null : RecentNotesCard(repo: repo, offlineService: service,
          isUnlocked: isUnlocked, offlineIds: offlineIds,
          onOpenNote: onOpenNote, onToggleOffline: (n) => unawaited(onToggleOffline(n))),
        recentFiles: ValueListenableBuilder<List<LibraryEntry>>(
          valueListenable: recentFiles,
          builder: (_, entries, __) => entries.isEmpty ? const SizedBox.shrink() : LibraryRecentFilesCard(
            entries: entries, initiallyExpanded: true,
            onOpen: onOpenRecent,
            onOptions: (entry) => unawaited(onRecentOptions(entry))),
        ));
    }
    return _dashboard!;
  }

}
