import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';

/// Only explicitly authored, user-facing text may be displayed verbatim.
class AppFailure implements Exception {
  const AppFailure(this.message);
  final String message;
}

String friendlyError(Object error, {String fallback = 'Something went wrong. Please try again.'}) {
  if (error is AppFailure) return error.message;
  if (error is SocketException) return 'Check your internet connection and try again.';
  if (error is TimeoutException) return 'The request took too long. Please try again.';
  if (error is FileSystemException) {
    if (error.osError?.errorCode == 28) return 'Not enough storage space. Free up some space and try again.';
    return 'Could not access the file. Check available storage and try again.';
  }
  final code = error is FirebaseException ? error.code
      : error is PlatformException ? error.code : '';
  switch (code) {
    case 'unavailable':
    case 'network_error':
    case 'network-request-failed':
      return 'Check your internet connection and try again.';
    case 'permission-denied':
      return 'You do not have access to this content.';
    case 'unauthenticated':
    case 'user-token-expired':
      return 'Please sign in again.';
    case 'too-many-requests':
    case 'resource-exhausted':
      return 'Too many requests. Try again shortly.';
    default:
      return fallback;
  }
}

/// Android DownloadManager failure codes, including a removed/missing request.
String updateDownloadError(int? reason) {
  switch (reason) {
    case 1006:
      return 'Not enough storage space for the update.';
    case 1007:
    case 1001:
    case 1009:
      return 'Could not save the update. Check your storage and try again.';
    case 404:
    case 410:
      return 'This update is no longer available. Check for updates again.';
    case 401:
    case 403:
    case 429:
      return 'The download server is unavailable. Try again shortly.';
    case 1004:
    case 1005:
    case 1008:
      return 'The download was interrupted. Check your connection and try again.';
    default:
      return 'Could not download the update. Check your connection and try again.';
  }
}
