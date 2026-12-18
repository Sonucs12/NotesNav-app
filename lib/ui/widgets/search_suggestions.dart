import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import '../../services/global_search_history.dart';
import 'note_type_icon.dart';
import 'list_row_style.dart';

/// Only this small panel listens to local history changes.
class SearchSuggestions extends StatelessWidget {
  const SearchSuggestions({required this.history, required this.query, required this.onSelect});
  final GlobalSearchHistory history;
  final ValueListenable<String?> query;
  final void Function(SearchSuggestion, {bool fillOnly}) onSelect;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String?>(
    valueListenable: query,
    builder: (_, text, __) => text == null ? const SizedBox.shrink() :
      ValueListenableBuilder<List<SearchSuggestion>>(
        valueListenable: history.entries,
        builder: (context, entries, _) {
          final matches = entries.where((e) => text.isEmpty ||
            (e.key != text && e.key.contains(text))).take(5).toList();
          if (matches.isEmpty) return const SizedBox.shrink();
          return RepaintBoundary(child: Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  Expanded(child: Text(text.isEmpty ? 'Recent searches' : 'Suggestions',
                    style: Theme.of(context).textTheme.titleSmall)),
                  if (text.isEmpty) TextButton(onPressed: () => unawaited(history.clear()),
                    child: const Text('Clear all')),
                ]),
                ConstrainedBox(constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height < 600 ? 112 : 184),
                  child: ListView.builder(
                    shrinkWrap: true, primary: false, padding: EdgeInsets.zero,
                    itemCount: matches.length,
                    itemBuilder: (context, index) {
                      final item = matches[index];
                      return ListTile(
                        key: ValueKey('search-suggestion-${item.key}'),
                        dense: true, minTileHeight: 44, minVerticalPadding: 0,
                        contentPadding: const EdgeInsets.only(left: 4),
                        horizontalTitleGap: 10,
                        leading: switch (item.kind) {
                          SearchSuggestionKind.subject => const Icon(Icons.history, size: 22),
                          SearchSuggestionKind.notes => const NoteTypeIcon.notes(size: 28),
                          SearchSuggestionKind.pyq => const NoteTypeIcon.pyq(size: 28),
                        },
                        title: Text(item.title, style: materialListTitleStyle(context),
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                        onTap: () => onSelect(item),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(tooltip: 'Use search text', icon: const Icon(Icons.north_west, size: 18),
                            onPressed: () => onSelect(item, fillOnly: true)),
                          IconButton(tooltip: 'Remove suggestion', icon: const Icon(Icons.close, size: 18),
                            onPressed: () => unawaited(history.remove(item))),
                        ]),
                      );
                    },
                  ),
                ),
              ]),
            ),
          )));
        },
      ),
  );
}
