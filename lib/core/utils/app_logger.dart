import 'package:flutter/foundation.dart';

/// Centralised logger. In release builds every method is a no-op so
/// nothing leaks via `flutter logs` / logcat / oslog. In debug we tag
/// the line and use [debugPrint] so the Flutter framework throttles
/// huge messages instead of dropping them silently.
///
/// Rules:
///   - Never log raw request/response bodies in release.
///   - Never log user IDs, profile data, message content, auth tokens,
///     file paths, or anything that would identify the user.
///   - When you must log an error in production, replace the message
///     with the exception type name (no .toString()).
class AppLogger {
  AppLogger._();

  static void debug(String message) {
    if (kDebugMode) debugPrint('[DEBUG] $message');
  }

  static void info(String message) {
    if (kDebugMode) debugPrint('[INFO]  $message');
  }

  static void warn(String message) {
    if (kDebugMode) debugPrint('[WARN]  $message');
  }

  static void error(String message, [Object? error, StackTrace? stack]) {
    if (kDebugMode) {
      debugPrint('[ERROR] $message: $error');
      if (stack != null) debugPrint(stack.toString());
    }
    // Production: forward [error.runtimeType] to crash reporting if /
    // when one is wired in. Do not include the message or stack — they
    // can carry PII captured at the call site.
  }
}
