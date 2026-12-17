import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'app_scrollbar.dart';

import 'app_search_field.dart';
import 'ui_spacing.dart';

/// Reusable local search route. Callers supply the already-loaded items and
/// their existing row builder, so search never scans storage or fetches data.
class AppFileSearchPage<T> extends StatefulWidget {
  const AppFileSearchPage({super.key, required this.items, required this.matches,
    required this.rowBuilder, this.hint = 'Search files', this.active});
  final List<T> items;
  final bool Function(T, String) matches;
  final Widget Function(BuildContext, T) rowBuilder;
  final String hint;
  final ValueListenable<bool>? active;

  @override
  State<AppFileSearchPage<T>> createState() => _AppFileSearchPageState<T>();
}
class _AppFileSearchPageState<T> extends State<AppFileSearchPage<T>> {
  String _query = '';
  List<T> _results = [];
  final _scroll = ScrollController();
  @override
  void dispose() { _scroll.dispose(); super.dispose(); }

  void _search(String text) {
    final query = text.trim().toLowerCase();
    if (query == _query) return;
    setState(() {
      _query = query;
      _results = query.isEmpty ? [] : widget.items.where((item) => widget.matches(item, query)).toList();
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Widget _body() {
    if (_query.isEmpty) return const SizedBox.expand();
    if (_results.isEmpty) return const Center(child: Text('No matching files'));
    return AppScrollbar(controller: _scroll, child: ListView.builder(
      controller: _scroll, padding: UiSpacing.page,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: _results.length, itemBuilder: (context, i) => widget.rowBuilder(context, _results[i]),
    ));
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: const BackButton(),
      titleSpacing: 0,
      title: Padding(padding: const EdgeInsets.only(right: 12),
        child: AppSearchField(hintText: widget.hint, compact: true, autofocus: true, onChanged: _search)),
    ),
    body: widget.active == null ? _body() : ValueListenableBuilder<bool>(
      valueListenable: widget.active!,
      builder: (_, active, __) => active ? _body() : const Center(child: Text('Account changed. Reopen Library.')),
    ),
  );
}
