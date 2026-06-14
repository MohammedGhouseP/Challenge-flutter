import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/constants/app_constants.dart';
import 'core/notifications/push_notification_service.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/app_lifecycle_observer.dart';
import 'navigation/app_router.dart';

class ChallengeApp extends ConsumerWidget {
  const ChallengeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(goRouterProvider);
    PushNotificationService.attachNavigator(router.go);

    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      themeMode: ThemeMode.dark,
      darkTheme: AppTheme.darkTheme,
      builder: (context, child) => AppLifecycleObserver(
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }
}
