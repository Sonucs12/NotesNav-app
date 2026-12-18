import 'package:flutter/material.dart';

/// Shared native input styling for authentication and document forms.
class AppFormField extends StatelessWidget {
  const AppFormField({
    super.key, this.controller, this.initialValue, this.enabled = true,
    this.maxLines = 1, this.keyboardType, this.textInputAction,
    this.autofillHints, this.autocorrect = true, this.enableSuggestions = true,
    this.obscureText = false, this.onChanged, this.onFieldSubmitted,
    this.validator, required this.decoration,
  });
  final TextEditingController? controller;
  final String? initialValue;
  final bool enabled, autocorrect, enableSuggestions, obscureText;
  final int? maxLines;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onChanged, onFieldSubmitted;
  final FormFieldValidator<String>? validator;
  final InputDecoration decoration;

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: TextFormField(
    controller: controller, initialValue: initialValue, enabled: enabled,
    maxLines: maxLines, keyboardType: keyboardType, textInputAction: textInputAction,
    autofillHints: autofillHints, autocorrect: autocorrect,
    enableSuggestions: enableSuggestions, obscureText: obscureText,
    onChanged: onChanged, onFieldSubmitted: onFieldSubmitted,
    validator: validator, decoration: decoration,
  ));
}
