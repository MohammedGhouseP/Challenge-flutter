import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import 'app.dart';
import 'core/analytics/analytics_service.dart';
import 'core/constants/app_colors.dart';
import 'core/constants/app_constants.dart';
import 'core/notifications/push_notification_service.dart';
import 'core/supabase/supabase_client.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load .env if present. Missing file is fine — keys may come from
  // --dart-define instead (e.g. CI / release builds).
  try {
    await dotenv.load(fileName: '.env');
  } catch (_) {
    // No .env bundled. AppConstants falls back to --dart-define values.
  }

  await SentryFlutter.init(
    (options) {
      options.dsn = AppConstants.sentryDsn;
      options.environment = kDebugMode ? 'development' : 'production';
      options.tracesSampleRate = 0.2;
      options.enableAutoSessionTracking = true;
      options.attachStacktrace = true;
      options.enableAutoNativeBreadcrumbs = true;
    },
    appRunner: _startApp,
  );
}

Future<void> _startApp() async {
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: AppColors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: AppColors.background,
    systemNavigationBarIconBrightness: Brightness.light,
  ));

  await AnalyticsService.initialize();
  await SupabaseService.initialize();
  await PushNotificationService.initialize();

  runApp(const ProviderScope(child: ChallengeApp()));
}
