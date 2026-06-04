import 'package:supabase_flutter/supabase_flutter.dart';

import '../constants/app_constants.dart';
import '../utils/secure_storage_service.dart';

/// Singleton-style accessor for the Supabase client.
class SupabaseService {
  SupabaseService._();

  static Future<void> initialize() async {
    final supabaseUrl = AppConstants.supabaseUrl;
    final supabaseAnonKey = AppConstants.supabaseAnonKey;

    assert(
      !supabaseUrl.contains('service_role'),
      'Service role key must never be bundled in the app',
    );
    assert(
      !supabaseAnonKey.contains('service_role'),
      'Service role key must never be bundled in the app',
    );
    assert(
      supabaseAnonKey.length > 20,
      'Anon key missing or malformed',
    );

    await Supabase.initialize(
      url: supabaseUrl,
      anonKey: supabaseAnonKey,
      authOptions: FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
        // Session JSON is persisted via flutter_secure_storage so the
        // refresh token never lands in SharedPreferences.
        localStorage: SecureLocalStorage(),
      ),
      realtimeClientOptions: const RealtimeClientOptions(
        logLevel: RealtimeLogLevel.info,
      ),
    );
  }

  static SupabaseClient get client => Supabase.instance.client;
  static GoTrueClient get auth => client.auth;
  static User? get currentUser => auth.currentUser;
  static String? get currentUserId => auth.currentUser?.id;
  static bool get isAuthenticated => currentUser != null;
}
