import 'package:flutter/material.dart';

import '../../services/app_errors.dart';

/// Shared short bottom notice, matching DeviceStream. Replace old messages
/// instead of building up a queue of stale toasts.
void showMessage(BuildContext context, String message, {
  bool error = false, SnackBarAction? action,
  Duration duration = const Duration(seconds: 4),
}) {
  if (!context.mounted) return;
  final colors = Theme.of(context).colorScheme;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..clearSnackBars()
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message, style: error ? TextStyle(color: colors.onError) : null),
        backgroundColor: error ? colors.error : null,
        duration: duration,
        action: action,
      ),
    );
}

void showError(BuildContext context, Object error, {String fallback = 'Something went wrong. Please try again.'}) {
  showMessage(context, friendlyError(error, fallback: fallback), error: true);
}
