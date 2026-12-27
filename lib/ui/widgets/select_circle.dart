import 'package:flutter/material.dart';

/// Round selection check used for every multi-select list in the app.
class SelectCircle extends StatelessWidget {
  const SelectCircle({super.key, required this.value, required this.onChanged, this.semanticLabel});

  final bool value;
  final ValueChanged<bool?>? onChanged;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => Checkbox(
    value: value,
    onChanged: onChanged,
    shape: const CircleBorder(),
    semanticLabel: semanticLabel,
  );
}
