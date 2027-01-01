import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

/// A lightweight, non-interactive page counter for the PDF viewer.
class PdfPageCounter extends StatefulWidget {
  const PdfPageCounter({super.key, required this.builder, this.visible});

  final ValueListenable<bool>? visible;

  final Widget Function(
    void Function(PdfDocument, PdfViewerController) onReady,
    void Function(int?) onPageChanged,
  ) builder;

  @override
  State<PdfPageCounter> createState() => _PdfPageCounterState();
}

class _PdfPageCounterState extends State<PdfPageCounter> {
  final _pages = ValueNotifier<({int current, int total})?>(null);
  int? _pendingPage;
  bool _pageScheduled = false;

  void _onReady(PdfDocument document, PdfViewerController controller) {
    final total = document.pages.length;
    final current = controller.pageNumber ?? 1;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || total <= 0) return;
      _pages.value = (current: current.clamp(1, total).toInt(), total: total);
    });
  }

  void _onPageChanged(int? page) {
    if (page == null) return;
    _pendingPage = page;
    if (_pageScheduled) return;
    _pageScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pageScheduled = false;
      if (!mounted) return;
      final previous = _pages.value;
      final latest = _pendingPage;
      _pendingPage = null;
      if (previous == null || latest == null) return;
      final current = latest.clamp(1, previous.total).toInt();
      if (current != previous.current) {
        _pages.value = (current: current, total: previous.total);
      }
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.builder(_onReady, _onPageChanged),
      Positioned(
        left: 0,
        right: 0,
        bottom: 12,
        child: IgnorePointer(
          child: Center(
            child: _Visibility(
              visible: widget.visible,
              child: ValueListenableBuilder<({int current, int total})?>(
              valueListenable: _pages,
              builder: (context, pages, child) => pages == null
                  ? const SizedBox.shrink()
                  : PdfPageLabel(current: pages.current, total: pages.total),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

class _Visibility extends StatelessWidget {
  const _Visibility({required this.visible, required this.child});
  final ValueListenable<bool>? visible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final value = visible;
    if (value == null) return child;
    return ValueListenableBuilder<bool>(
      valueListenable: value,
      child: child,
      builder: (_, show, child) => AnimatedOpacity(
        opacity: show ? 1 : 0,
        duration: const Duration(milliseconds: 180),
        child: child,
      ),
    );
  }
}

class PdfPageLabel extends StatelessWidget {
  const PdfPageLabel({super.key, required this.current, required this.total});

  final int current;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: 'Page $current of $total',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(
            '$current / $total',
            style: theme.textTheme.bodySmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
