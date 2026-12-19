import 'dart:async';

import 'package:flutter/material.dart';

import 'ui_spacing.dart';

/// DeviceStream-style search field, shared by all NotesNav searches.
class AppSearchField extends StatefulWidget {
  const AppSearchField({
    super.key,
    required this.hintText,
    required this.onChanged,
    this.compact = false,
    this.initialText = '',
    this.syncInitialText = false,
    this.autofocus = false,
    this.onSubmitted,
    this.controller,
    this.rotatingHints = const [],
  });

  final String hintText;
  final List<String> rotatingHints;
  final ValueChanged<String> onChanged;
  final bool compact;
  final String initialText;
  final bool syncInitialText;
  final bool autofocus;
  final ValueChanged<String>? onSubmitted;
  final TextEditingController? controller;

  @override
  State<AppSearchField> createState() => _AppSearchFieldState();
}

class _AppSearchFieldState extends State<AppSearchField> {
  late TextEditingController _controller = widget.controller ?? TextEditingController(text: widget.initialText);
  final _focused = ValueNotifier(false);
  Timer? _hintTimer;
  final _hintIndex = ValueNotifier<int>(-1);
  bool _allowHints = true;
  late final _hasText = ValueNotifier(_controller.text.isNotEmpty);

  @override
  void initState() {
    super.initState();
    _hasText.value = _controller.text.isNotEmpty;
    _controller.addListener(_textChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _allowHints = !MediaQuery.disableAnimationsOf(context) && TickerMode.of(context);
    _syncHintTimer();
  }

  void _syncHintTimer() {
    if (widget.rotatingHints.isEmpty || _controller.text.isNotEmpty ||
        !_allowHints) {
      _hintTimer?.cancel();
      _hintTimer = null;
      return;
    }
    _hintTimer ??= Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted && _controller.text.isEmpty && widget.rotatingHints.isNotEmpty) {
        _hintIndex.value = (_hintIndex.value + 1) % widget.rotatingHints.length;
      }
    });
  }

  void _textChanged() {
    _hasText.value = _controller.text.isNotEmpty;
    if (widget.rotatingHints.isNotEmpty) _syncHintTimer();
  }

  @override
  void didUpdateWidget(covariant AppSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rotatingHints != widget.rotatingHints) {
      _hintIndex.value = -1;
      _syncHintTimer();
    }
    if (oldWidget.controller != widget.controller) {
      _controller.removeListener(_textChanged);
      if (oldWidget.controller == null) _controller.dispose();
      _controller = widget.controller ?? TextEditingController(text: widget.initialText);
      _controller.addListener(_textChanged);
      _textChanged();
    }
    if (widget.controller == null && widget.syncInitialText && widget.initialText != oldWidget.initialText &&
        _controller.text != widget.initialText) {
      _controller.value = TextEditingValue(text: widget.initialText,
        selection: TextSelection.collapsed(offset: widget.initialText.length));
    }
  }

  @override
  void dispose() {
    _hintTimer?.cancel();
    _hintIndex.dispose();
    _controller.removeListener(_textChanged);
    if (widget.controller == null) _controller.dispose();
    _focused.dispose();
    _hasText.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final compact = widget.compact;
    final field = TextField(
          controller: _controller,
          autofocus: widget.autofocus,
          style: theme.textTheme.bodyMedium?.copyWith(fontSize: 16, fontWeight: FontWeight.w400),
          textAlignVertical: TextAlignVertical.center,
          textInputAction: TextInputAction.search,
          onChanged: widget.onChanged,
          onSubmitted: widget.onSubmitted,
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          decoration: InputDecoration(
            isDense: true,
            filled: false,
            contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: compact ? 6 : 12),
            prefixIconConstraints: compact ? const BoxConstraints(minWidth: 40, minHeight: 41) : null,
            suffixIconConstraints: compact ? const BoxConstraints(minWidth: 40, minHeight: 41) : null,
            prefixIcon: const Padding(
              padding: EdgeInsets.only(left: 8),
              child: Icon(Icons.search, size: 20),
            ),
            suffixIcon: ValueListenableBuilder<bool>(
              valueListenable: _hasText,
              builder: (context, hasText, child) => !hasText
                  ? SizedBox.square(dimension: compact ? 40 : 48)
                  : IconButton(
                      tooltip: 'Clear',
                      style: compact ? IconButton.styleFrom(
                        minimumSize: const Size.square(40),
                        maximumSize: const Size.square(40),
                        padding: EdgeInsets.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.standard,
                      ) : null,
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () {
                        _controller.clear();
                        widget.onChanged('');
                      },
                    ),
            ),
            hintText: widget.rotatingHints.isEmpty ? widget.hintText : null,
            hint: widget.rotatingHints.isEmpty ? null : ValueListenableBuilder<int>(
              valueListenable: _hintIndex,
              builder: (_, index, __) {
                final hint = index >= 0 && index < widget.rotatingHints.length
                    ? widget.rotatingHints[index] : widget.hintText;
                return RepaintBoundary(child: ClipRect(child: AnimatedSwitcher(
                  duration: _allowHints ? const Duration(milliseconds: 300) : Duration.zero,
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      for (final child in previous) ExcludeSemantics(child: child),
                      if (current != null) current,
                    ],
                  ),
                  transitionBuilder: (child, animation) => AnimatedBuilder(
                    animation: animation, child: child,
                    builder: (_, child) {
                      final outgoing = animation.status == AnimationStatus.reverse;
                      return FractionalTranslation(
                        translation: Offset(0, (outgoing ? -1 : 1) * (1 - animation.value)),
                        child: Opacity(opacity: animation.value, child: child),
                      );
                    },
                  ),
                  child: Text(hint, key: ValueKey(hint), maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(fontSize: 16,
                      fontWeight: FontWeight.w400, color: colors.onSurfaceVariant)),
                )));
              },
            ),
            hintMaxLines: 1,
            hintStyle: theme.textTheme.bodyMedium?.copyWith(
              fontSize: 16, fontWeight: FontWeight.w400, color: colors.onSurfaceVariant,
            ),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
          ),
    );

    return RepaintBoundary(child: Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) => _focused.value = focused,
      child: ValueListenableBuilder<bool>(
        valueListenable: _focused,
        child: RepaintBoundary(child: field),
        builder: (context, focused, child) => AnimatedContainer(
          constraints: compact ? const BoxConstraints(minHeight: UiSpacing.compactSearchHeight) : null,
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: focused ? colors.primary : colors.outlineVariant, width: 1.5),
            boxShadow: [BoxShadow(
              color: colors.primary.withValues(alpha: focused ? .3 : 0),
              blurRadius: focused ? 10 : 0,
            )],
          ),
          child: child,
        ),
      ),
    ));
  }
}
