import 'package:flutter/material.dart';

TextStyle? authHeadingStyle(BuildContext context) => Theme.of(context)
    .textTheme.headlineLarge?.copyWith(
      fontWeight: FontWeight.w700, height: 1.13,
      color: Theme.of(context).colorScheme.onSurface,
    );

TextStyle? authDescriptionStyle(BuildContext context) => Theme.of(context)
    .textTheme.bodyLarge?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.5,
      letterSpacing: 0,
    );
