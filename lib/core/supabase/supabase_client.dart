import 'package:supabase_flutter/supabase_flutter.dart';

import '../constants/app_constants.dart';

/// Singleton-style accessor for the Supabase client.
class SupabaseService {
  SupabaseService._();

  static Future<void> initialize() async {
    await Supabase.initialize(
      url: AppConstants.supabaseUrl,
      anonKey: AppConstants.supabaseAnonKey,
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
      ),
      realtimeClientOptions: const RealtimeClientOptions(
        logLevel: RealtimeLogLevel.info,
      ),
    );
  }

  static SupabaseClient get client => Supabase.instance.client;
  static GoTrueClient    get auth   => client.auth;
  static User?           get currentUser => auth.currentUser;
  static String?         get currentUserId => auth.currentUser?.id;
  static bool            get isAuthenticated => currentUser != null;
}
