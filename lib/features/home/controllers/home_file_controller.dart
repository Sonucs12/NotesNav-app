import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../models/note_models.dart';
import '../../../services/notes_repository.dart';
import '../../../services/offline_pdf_service.dart';
import '../../../services/web_pdf_recents.dart';
import '../../../ui/widgets/app_bottom_sheet.dart';
import '../../../ui/widgets/messages.dart';
import '../../../ui/widgets/youtube_lecture_action.dart';
import '../../library_space/add_to_space.dart';
import '../../library_space/library_pdf_open.dart';
import '../../library_space/library_recent_files_card.dart';
import '../../library_space/library_share_sheet.dart';
import '../../library_space/library_store.dart';
import '../../library_space/space_file_options.dart';
import '../../pdf_studio/screens/generated_pdfs_screen.dart';
import '../../pdf_studio/services/studio_files.dart';
import '../../pdf_studio/services/studio_share.dart';
import '../../pdf_studio/services/studio_storage.dart';
import '../../pdf_studio/widgets/studio_share_sheet.dart';
import '../../reading_progress/continue_reading.dart';
import '../../reading_progress/reading_position_store.dart';

/// Handles file imports, recent files and their actions for the current account.
/// Every asynchronous operation captures the session and checks it before use.
class HomeFileController {
  HomeFileController({required NotesRepository repository,
    required this.currentService, required this.currentContext,
    required this.isMounted, required this.onOpenNote,
    required this.isStudioOpen, required this.onOpenStudio}) : _repo = repository;

  final NotesRepository _repo;
  final OfflinePdfService Function() currentService;
  final BuildContext Function() currentContext;
  final bool Function() isMounted, isStudioOpen;
  final void Function(PdfNote) onOpenNote;
  final Future<void> Function(SharedStudioJson) onOpenStudio;
  bool _disposed = false;
  bool get mounted => !_disposed && isMounted();
  BuildContext get context => currentContext();
  OfflinePdfService get _offline => currentService();
  bool get _openingStudio => isStudioOpen();
  final _recentFiles = ValueNotifier<List<LibraryEntry>>(const []);
  ValueListenable<List<LibraryEntry>> get recentFiles => _recentFiles;
  late WebPdfRecents _pdfRecents = WebPdfRecents(_offline.userId);
  late ReadingPositionStore _readingStore = ReadingPositionStore(_offline.userId);
  final _continueReading = ValueNotifier<ReadingResume?>(null);
  ValueListenable<ReadingResume?> get continueReading => _continueReading;
  List<LibraryEntry> _readingCandidates = const [];
  int _readingLoad = 0;
  int _recentLoad = 0;
  bool _openingRecentPdf = false;
  bool _receivingShare = false, _receivingJson = false;

  void start() {
    _pdfRecents.revision.addListener(_recentChanged);
    _readingStore.revision.addListener(_readingChanged);
    unawaited(loadRecentFiles());
  }

  void changeAccount() {
    _pdfRecents.revision.removeListener(_recentChanged);
    _readingStore.revision.removeListener(_readingChanged);
    _pdfRecents = WebPdfRecents(_offline.userId);
    _readingStore = ReadingPositionStore(_offline.userId);
    _pdfRecents.revision.addListener(_recentChanged);
    _readingStore.revision.addListener(_readingChanged);
    _readingLoad++;
    _readingCandidates = const [];
    _continueReading.value = null;
    _recentFiles.value = const [];
    unawaited(loadRecentFiles());
  }

  void dispose() {
    _disposed = true;
    _pdfRecents.revision.removeListener(_recentChanged);
    _readingStore.revision.removeListener(_readingChanged);
    _continueReading.dispose();
    _recentFiles.dispose();
  }

  Future<void> receiveSharedPdfs() async {
    if (!mounted || _receivingShare) return;
    _receivingShare = true;
    try {
      while (mounted) {
        final batch = await LibraryShareReceiver.take();
        if (batch == null) break;
        var saved = false;
        final service = _offline;
        bool active() => mounted && identical(service, _offline) && service.active.value;
        final store = LibraryStore(service.userId);
        try {
          if (!active()) continue;
          if (batch.files.isEmpty) {
            showMessage(context, 'No readable PDFs were shared.', error: true);
            continue;
          }
          final entries = await store.load();
          if (!active()) continue;
          final selection = await showLibraryShareSheet(context, batch: batch, entries: entries);
          if (selection == null || !active()) continue;
          showMessage(context, 'Adding PDFs to Space…');
          final prepared = await LibraryShareReceiver.prepare(batch.id, store.scope);
          if (!active()) continue;
          final result = await store.importShared(destination: selection.destination,
            newFolders: selection.newFolders, files: prepared.files, active: active);
          saved = true;
          if (active()) {
            unawaited(loadRecentFiles());
            final failed = prepared.skipped;
            final message = result.added == 0 ? 'These PDFs are already in this folder.'
                : 'Added ${result.added} ${result.added == 1 ? 'PDF' : 'PDFs'} to Space.';
            showMessage(context, failed > 0 ? '$message $failed unavailable.' : message);
          }
        } catch (e) {
          if (active()) showError(context, e, fallback: 'Could not add the shared PDFs. Try again.');
        } finally {
          await LibraryShareReceiver.finish(batch.id, saved: saved);
        }
      }
    } catch (_) {
      // A missing native channel must not affect normal app startup.
    } finally {
      _receivingShare = false;
    }
  }

  Future<void> receiveSharedJson() async {
    if (!mounted || _receivingJson) return;
    _receivingJson = true;
    try {
      while (mounted) {
        final service = _offline;
        bool active() => mounted && identical(service, _offline) && service.active.value;
        final shared = await StudioShareReceiver.take();
        if (shared == null || !mounted) break;
        if (!active()) continue;
        if (_openingStudio) {
          showMessage(context, 'PDF Studio is already open. Close it and share the file again.', error: true);
          continue;
        }
        final mode = await detectStudioMode(shared.text);
        if (!active()) continue;
        if (mode == null) {
          showMessage(context, 'This JSON is not a NotesNav notes, PYQ or lab file.', error: true);
          continue;
        }
        final replace = await showStudioShareSheet(context, shared, mode);
        if (replace == true && active()) unawaited(onOpenStudio(shared));
      }
    } catch (_) {
      // A missing native channel must not affect normal app startup.
    } finally {
      _receivingJson = false;
    }
  }

  void _recentChanged() => unawaited(loadRecentFiles());

  Future<void> loadRecentFiles() async {
    if (!mounted) return;
    final service = _offline;
    final generation = ++_recentLoad;
    try {
      final lists = await Future.wait([LibraryStore(service.userId).load(), _pdfRecents.loadAll()]);
      if (mounted && identical(service, _offline) && service.active.value && generation == _recentLoad) {
        final entries = [...lists[0], ...lists[1]];
        // Use the full recents/library set, not the dashboard's pinned/top-ten list.
        _readingCandidates = entries.where((e) =>
          !e.folder && !e.isStudioPdf && e.opened > 0).toList();
        _updateRecentFiles(entries);
        unawaited(_refreshContinueReading());
      }
    } catch (_) { /* local library remains accessible for retry */ }
  }

  void _readingChanged() => unawaited(_refreshContinueReading());

  Future<void> _refreshContinueReading() async {
    if (!mounted) return;
    final service = _offline;
    final store = _readingStore;
    final generation = ++_readingLoad;
    final entries = _readingCandidates;
    try {
      final positions = await store.readMany(entries.map(ReadingResume.documentId));
      if (!mounted || !identical(service, _offline) || !service.active.value ||
          generation != _readingLoad) return;
      final next = latestReadingResume(entries, positions);
      final old = _continueReading.value;
      // An open on the same saved page does not cause a dashboard repaint.
      if (next == null && old == null) return;
      if (next != null && old != null &&
          next.entry.id == old.entry.id && next.entry.name == old.entry.name &&
          next.entry.uri == old.entry.uri && next.entry.size == old.entry.size &&
          mapEquals(next.entry.recentNote?.toJson(), old.entry.recentNote?.toJson()) &&
          next.position.page == old.position.page && next.position.total == old.position.total) return;
      _continueReading.value = next;
    } catch (_) { /* Reading history must never block the dashboard. */ }
  }

  void _updateRecentFiles(List<LibraryEntry> entries) {
    final next = libraryRecentFiles(entries);
    final old = _recentFiles.value;
    // Timestamp-only changes do not change the card if the displayed order
    // and metadata stay the same.
    if (old.length == next.length && List.generate(next.length, (i) => i).every((i) {
      final a = old[i], b = next[i];
      return a.id == b.id && a.name == b.name && a.size == b.size &&
        a.uri == b.uri && a.recentPinnedAt == b.recentPinnedAt &&
        mapEquals(a.recentNote?.toJson(), b.recentNote?.toJson());
    })) return;
    _recentFiles.value = next;
  }

  Future<void> openRecentPdf(LibraryEntry entry) async {
    if (_openingRecentPdf || entry.folder) return;
    if (entry.recentNote != null || entry.id.startsWith('web-')) {
      await _openTrackedRecent(entry);
      return;
    }
    final service = _offline;
    bool active() => mounted && identical(service, _offline) && service.active.value;
    final store = LibraryStore(service.userId);
    _openingRecentPdf = true;
    try {
      final entries = await store.load();
      if (!active()) return;
      final current = entries.where((e) => e.id == entry.id && !e.folder).firstOrNull;
      if (current == null) {
        unawaited(loadRecentFiles());
        showMessage(context, 'This file is no longer in your library.');
        return;
      }
      Future<void> update(LibraryEntry Function(LibraryEntry) change) async {
        final latest = await store.load();
        if (!active()) return;
        final next = [for (final e in latest) e.id == current.id ? change(e) : e];
        await store.save(next, previous: latest);
        if (active()) unawaited(loadRecentFiles());
      }
      await openLibraryPdf(context: context, service: service, entry: current,
        isActive: active,
        onOpened: (time) => update((e) => e.copy(opened: time)),
        onLocate: () async {
          final rows = await StudioFiles.channel.invokeListMethod<dynamic>('linkPdfs', {'multiple': false});
          if (!active() || rows == null || rows.isEmpty) return;
          final row = rows.first as Map;
          await update((e) => e.copy(uri: row['uri'] as String, size: (row['size'] as num?)?.toInt() ?? 0));
        });
    } catch (e) {
      if (active()) showError(context, e, fallback: 'Could not open the PDF. Try again.');
    } finally {
      _openingRecentPdf = false;
    }
  }

  Future<void> _openTrackedRecent(LibraryEntry entry) async {
    final service = _offline;
    bool active() => mounted && identical(service, _offline) && service.active.value;
    _openingRecentPdf = true;
    try {
      var note = WebPdfRecents.noteFor(entry);
      if (note.id.startsWith('studio-')) {
        final files = await StudioStorage(service.userId).list();
        if (!active()) return;
        final pdf = files.where((e) => 'studio-${e.id}' == note.id).firstOrNull;
        if (pdf == null) {
          showMessage(context, 'This generated PDF is no longer available.', error: true);
          return;
        }
        await previewStudioPdf(context, pdf, offlineService: service);
        return;
      }
      if (!note.isPremium && note.resolvedPdfUrl == null && await service.getOfflineNote(note.id) == null) {
        if (note.id.startsWith('web-')) {
          if (active()) showMessage(context, 'This offline copy is no longer available. Search for the PDF again.', error: true);
          return;
        }
        final resolved = await _repo.resolveOfflineNote(note.id);
        if (!active()) return;
        if (resolved == null) {
          showMessage(context, 'This PDF is no longer available.', error: true);
          return;
        }
        note = resolved.withoutPremiumDelivery();
      }
      if (active()) onOpenNote(note);
    } catch (error) {
      if (active()) showError(context, error, fallback: 'Could not open the PDF.');
    } finally {
      _openingRecentPdf = false;
    }
  }

  Future<void> recentOptions(LibraryEntry entry) async {
    final service = _offline;
    bool active() => mounted && identical(service, _offline) && service.active.value;
    if (entry.isPdfReference || (entry.recentNote == null && !entry.id.startsWith('web-'))) {
      await showSpaceFileOptions(context: context, service: service, entry: entry,
        isActive: active, recent: true, onOpen: openRecentPdf, onChanged: loadRecentFiles);
      return;
    }
    final action = await showAppBottomSheet<String>(context: context, builder: (ctx) =>
      AppSheetMenu(title: entry.name, icon: Icons.picture_as_pdf_outlined, children: [
        AppSheetActionRow(icon: Icons.open_in_new, title: 'Open PDF', onTap: () => Navigator.pop(ctx, 'open')),
        AddToSpaceMenuRow(onTap: () => Navigator.pop(ctx, 'space')),
        if (entry.recentNote != null && canShowYoutubeLectures(entry.recentNote!))
          YoutubeLectureMenuRow(onTap: () => Navigator.pop(ctx, 'youtube')),
        AppSheetActionRow(icon: Icons.push_pin_outlined, title: entry.recentPinnedAt > 0 ? 'Unpin' : 'Pin',
          onTap: () => Navigator.pop(ctx, 'pin')),
        AppSheetActionRow(icon: Icons.delete_outline, title: 'Remove from recent files', destructive: true,
          onTap: () => Navigator.pop(ctx, 'remove')),
      ]));
    if (!active()) return;
    if (action == 'open') await openRecentPdf(entry);
    if (action == 'space') await addPdfToSpace(context, service, WebPdfRecents.noteFor(entry), size: entry.size);
    if (action == 'youtube' && active()) {
      final note = WebPdfRecents.noteFor(entry);
      await openYoutubeLectures(context, title: note.title, subject: note.subjectName, isPyq: note.isPyq);
    }
    if (action == 'pin') await _pdfRecents.togglePin(entry.id, active);
    if (action == 'remove') await _pdfRecents.remove(entry.id, active);
  }

}
