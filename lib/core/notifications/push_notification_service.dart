import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../analytics/analytics_service.dart';
import '../supabase/supabase_client.dart';
import 'notification_router.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
}

class PushNotificationService {
  PushNotificationService._();

  static FirebaseMessaging? _messaging;
  static StreamSubscription<String>? _tokenRefreshSubscription;
  static StreamSubscription<RemoteMessage>? _openedAppSubscription;
  static String? _currentToken;
  static String? _pendingRoute;
  static void Function(String route)? _navigate;
  static bool _available = false;

  static bool get _supportsPush {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  static Future<void> initialize() async {
    if (!_supportsPush) return;

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    try {
      await Firebase.initializeApp();
      final messaging = FirebaseMessaging.instance;
      _messaging = messaging;
      _available = true;

      _openedAppSubscription ??=
          FirebaseMessaging.onMessageOpenedApp.listen(_handleOpenedMessage);

      // Foreground banners are already driven by the notifications table
      // realtime stream, which avoids showing the same event twice.
      FirebaseMessaging.onMessage.listen((_) {});

      final initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null) _handleOpenedMessage(initialMessage);

      _tokenRefreshSubscription ??=
          messaging.onTokenRefresh.listen(_handleTokenRefresh);
    } catch (_) {
      // Native Firebase project files are supplied per environment. Do not
      // crash the running app if an installed build is partially configured.
      _available = false;
    }
  }

  static void attachNavigator(void Function(String route) navigate) {
    _navigate = navigate;
    final pending = _pendingRoute;
    if (pending == null) return;
    _pendingRoute = null;
    scheduleMicrotask(() => navigate(pending));
  }

  static Future<void> registerForCurrentUser() async {
    final messaging = _messaging;
    final uid = SupabaseService.currentUserId;
    if (!_available || messaging == null || uid == null) return;

    try {
      final profile = await SupabaseService.client
          .from('profiles')
          .select('notification_preferences')
          .eq('id', uid)
          .maybeSingle();
      final prefs = profile?['notification_preferences'];
      if (prefs is Map && prefs['push_notifications'] == false) return;

      final settings = await messaging.requestPermission(
        alert: true,
        announcement: false,
        badge: true,
        carPlay: false,
        criticalAlert: false,
        provisional: false,
        sound: true,
      );
      if (settings.authorizationStatus != AuthorizationStatus.authorized &&
          settings.authorizationStatus != AuthorizationStatus.provisional) {
        return;
      }

      final token = await messaging.getToken();
      if (token == null || token.isEmpty) return;
      _currentToken = token;
      await _upsertToken(uid, token);
    } catch (_) {
      // Push registration is best-effort and must never block login.
    }
  }

  static Future<void> unregisterCurrentUser() async {
    final uid = SupabaseService.currentUserId;
    if (!_available || uid == null) return;

    try {
      final token = _currentToken ?? await _messaging?.getToken();
      if (token != null && token.isNotEmpty) {
        await _deleteToken(uid, token);
      }
    } catch (_) {
      // Local sign-out still needs to continue if cleanup cannot reach the DB.
    } finally {
      _currentToken = null;
    }
  }

  static Future<void> _handleTokenRefresh(String token) async {
    final uid = SupabaseService.currentUserId;
    if (uid == null || token.isEmpty) return;

    final oldToken = _currentToken;
    _currentToken = token;
    try {
      if (oldToken != null && oldToken != token) {
        await _deleteToken(uid, oldToken);
      }
      await _upsertToken(uid, token);
    } catch (_) {
      // A later login or token refresh retries registration.
    }
  }

  static Future<void> _upsertToken(String uid, String token) async {
    await SupabaseService.client.from('device_tokens').upsert(
      {
        'user_id': uid,
        'token': token,
        'platform':
            defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
      },
      onConflict: 'user_id,token',
    );
  }

  static Future<void> _deleteToken(String uid, String token) async {
    await SupabaseService.client
        .from('device_tokens')
        .delete()
        .eq('user_id', uid)
        .eq('token', token);
  }

  static void _handleOpenedMessage(RemoteMessage message) {
    final type = message.data['type'];
    if (type is String && type.isNotEmpty) {
      unawaited(
        AnalyticsService.capture(
          'push_notification_opened',
          properties: {'type': type},
        ),
      );
    }
    final route = routeForNotificationPayload(message.data);
    final navigate = _navigate;
    if (navigate == null) {
      _pendingRoute = route;
    } else {
      navigate(route);
    }
  }
}
