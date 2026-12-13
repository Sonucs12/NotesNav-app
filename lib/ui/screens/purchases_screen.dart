import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import '../widgets/empty_state.dart';
import '../widgets/note_tile.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';

class PurchasesScreen extends StatelessWidget {
  const PurchasesScreen({
    super.key,
    required this.userEmail,
    required this.notes,
    required this.loading,
    required this.offlineIds,
    required this.onRefresh,
    required this.onOpenLogin,
    required this.onOpenNote,
    required this.onSaveOffline,
  });

  final String? userEmail;
  final List<PdfNote> notes;
  final bool loading;
  final Set<String> offlineIds;
  final Future<void> Function() onRefresh;
  final VoidCallback onOpenLogin;
  final void Function(PdfNote note) onOpenNote;
  final void Function(PdfNote note) onSaveOffline;

  @override
  Widget build(BuildContext context) {
    return PageBody(
      title: 'My Purchases',
      subtitle: 'Premium notes unlocked for your NotesNav account.',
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
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  onPressed: loading ? null : () => onRefresh(),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Refresh'),
                ),
              ),
              if (loading)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (notes.isEmpty)
                const EmptyState(
                  Icons.inventory_2_outlined,
                  'No purchased or granted notes found yet.',
                )
              else
                Column(
                  children: notes
                      .map(
                        (note) => NoteTile(
                          note: note,
                          isUnlocked: true,
                          isSavedOffline: offlineIds.contains(note.id),
                          onTap: () => onOpenNote(note),
                          onSaveOffline: () => onSaveOffline(note),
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
