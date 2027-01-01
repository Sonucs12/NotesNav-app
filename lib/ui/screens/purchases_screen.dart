import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import '../../services/offline_pdf_service.dart';
import '../../core/utils/pdf_order.dart';
import '../widgets/empty_state.dart';
import '../widgets/note_tile.dart';
import '../widgets/note_options_sheet.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';
import '../widgets/skeleton.dart';

class PurchasesScreen extends StatelessWidget {
  const PurchasesScreen({
    super.key,
    required this.userEmail,
    required this.notes,
    required this.loading,
    required this.offlineIds,
    required this.onOpenLogin,
    required this.onOpenNote,
    required this.onSaveOffline,
    this.offlineService,
    this.onRefresh,
  });

  final String? userEmail;
  final OfflinePdfService? offlineService;
  final List<PdfNote> notes;
  final bool loading;
  final Future<void> Function()? onRefresh;
  final Set<String> offlineIds;
  final VoidCallback onOpenLogin;
  final void Function(PdfNote note) onOpenNote;
  final void Function(PdfNote note) onSaveOffline;

  @override
  Widget build(BuildContext context) {
    return PageBody(
      title: 'My Purchases',
      onRefresh: userEmail == null ? null : onRefresh,
      children: [
        if (userEmail == null)
          SectionCard(
            icon: Icons.lock_open_outlined,
            title: 'Sign in required',
            children: [
              const Text(
                'Sign in with the same email you use on NotesNav Web to access your granted and purchased PDFs.',
              ),
              FilledButton.icon(
                onPressed: onOpenLogin,
                icon: const Icon(Icons.login),
                label: const Text('Go to Sign In'),
              ),
            ],
          )
        else
          SectionCard(
            icon: Icons.workspace_premium_outlined,
            title: 'Unlocked Notes (${notes.length})',
            children: [
              if (loading)
                const SkeletonSectionList()
              else if (notes.isEmpty)
                const EmptyState(
                  Icons.inventory_2_outlined,
                  'No purchased or granted notes found yet.',
                )
              else
                SectionCardRows(
                  children: orderPdfNotes(notes)
                      .map(
                        (note) => NoteTile(
                          note: note,
                          isUnlocked: true,
                          isSavedOffline: offlineIds.contains(note.id),
                          onTap: () => onOpenNote(note),
                          onSaveOffline: () => onSaveOffline(note),
                          onLongPress: () => showNoteOptionsSheet(context: context, note: note, service: offlineService,
                            isUnlocked: true, isSavedOffline: offlineIds.contains(note.id),
                            onOpen: () => onOpenNote(note), onToggleOffline: () => onSaveOffline(note)),
                        ),
                      )
                      .toList(),
                ),
            ],
          ),
      ],
    );
  }
}
