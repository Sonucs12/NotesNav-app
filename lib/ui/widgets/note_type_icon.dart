import 'package:flutter/material.dart';

import 'ui_spacing.dart';

/// The same document icon for notes and question papers.
/// Pass the label and its colors to reuse the component for either type.
class NoteTypeIcon extends StatelessWidget {
  const NoteTypeIcon({
    super.key,
    required this.label,
    required this.labelColor,
    required this.labelTextColor,
    this.size = UiSpacing.noteIconSize,
  });

  const NoteTypeIcon.notes({Key? key, double size = UiSpacing.noteIconSize})
      : this(
          key: key,
          label: 'NOTES',
          labelColor: const Color(0xFFC62828),
          labelTextColor: Colors.white,
          size: size,
        );

  const NoteTypeIcon.pyq({Key? key, double size = UiSpacing.noteIconSize})
      : this(
          key: key,
          label: 'PYQ',
          labelColor: const Color(0xFFFFD54F),
          labelTextColor: const Color(0xFF332600),
          size: size,
        );

  const NoteTypeIcon.pdf({Key? key, double size = UiSpacing.noteIconSize})
      : this(key: key, label: 'PDF', labelColor: const Color(0xFFC62828),
          labelTextColor: Colors.white, size: size);

  final String label;
  final Color labelColor;
  final Color labelTextColor;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.outline.withValues(alpha: .24), width: .8),
          ),
          child: Stack(
            alignment: Alignment.topCenter,
            children: [
              Positioned(
                top: size * 0.08,
                child: Icon(
                  Icons.description_outlined,
                  color: colors.onSurfaceVariant,
                  size: size * 0.68,
                ),
              ),
              Positioned(
                left: size * 0.07,
                right: size * 0.07,
                bottom: size * 0.09,
                height: size * 0.32,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: labelColor,
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: labelTextColor,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
