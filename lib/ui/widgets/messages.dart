import 'package:flutter/material.dart';

import '../../services/app_errors.dart';

/// Reuse a longer display time for instructions and important errors.
enum MessageDuration {
  normal(Duration(seconds: 4)),
  important(Duration(seconds: 8));

  const MessageDuration(this.value);
  final Duration value;
}

/// Shared bottom notice. Explicit duration overrides the preset when needed.
void showMessage(BuildContext context, String message, {
  bool error = false, SnackBarAction? action,
  MessageDuration variant = MessageDuration.normal,
  Duration? duration,
}) {
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  showMessengerMessage(messenger, message, error: error, action: action,
    variant: variant, duration: duration);
}

/// Also usable by app-level events (deep links, notifications) that don't
/// have a screen context. All messages share one style and replacement policy.
void showMessengerMessage(ScaffoldMessengerState messenger, String message, {
  bool error = false, SnackBarAction? action,
  MessageDuration variant = MessageDuration.normal,
  Duration? duration,
}) {
  if (!messenger.mounted) return;
  final colors = Theme.of(messenger.context).colorScheme;
  messenger
    ..clearSnackBars()
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message, style: error ? TextStyle(color: colors.onError) : null),
        backgroundColor: error ? colors.error : null,
        duration: duration ?? variant.value,
        action: action,
      ),
    );
}

void showError(BuildContext context, Object error, {
  String fallback = 'Something went wrong. Please try again.',
  MessageDuration variant = MessageDuration.normal,
  Duration? duration,
}) {
  showMessage(context, friendlyError(error, fallback: fallback), error: true,
    variant: variant, duration: duration);
}
