import 'package:posthog_flutter/posthog_flutter.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../constants/app_constants.dart';

class AnalyticsService {
  AnalyticsService._();

  static bool _enabled = false;

  static Future<void> initialize() async {
    final apiKey = AppConstants.posthogApiKey;
    if (apiKey.isEmpty) return;

    try {
      final config = PostHogConfig(apiKey)..host = 'https://app.posthog.com';
      await Posthog().setup(config);
      _enabled = true;
    } catch (error, stackTrace) {
      await Sentry.captureException(error, stackTrace: stackTrace);
    }
  }

  static Future<void> capture(
    String eventName, {
    Map<String, Object>? properties,
  }) async {
    if (!_enabled) return;
    try {
      await Posthog().capture(
        eventName: eventName,
        properties: properties,
      );
    } catch (error, stackTrace) {
      await Sentry.captureException(error, stackTrace: stackTrace);
    }
  }

  static Future<void> identify({
    required String userId,
    String? username,
  }) async {
    if (!_enabled) return;
    try {
      await Posthog().identify(
        userId: userId,
        userProperties: {
          if (username != null && username.isNotEmpty) 'username': username,
        },
      );
    } catch (error, stackTrace) {
      await Sentry.captureException(error, stackTrace: stackTrace);
    }
  }

  static Future<void> reset() async {
    if (!_enabled) return;
    try {
      await Posthog().reset();
    } catch (error, stackTrace) {
      await Sentry.captureException(error, stackTrace: stackTrace);
    }
  }
}
