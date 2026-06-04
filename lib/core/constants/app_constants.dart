import 'package:flutter_dotenv/flutter_dotenv.dart';

class AppConstants {
  AppConstants._();

  static const String appName = 'Challenge';
  static const String tagline = 'Post. Challenge. Connect.';

  /// Reads from .env loaded via flutter_dotenv. Falls back to --dart-define
  /// values so CI / production builds can override without shipping .env.
  static String get supabaseUrl {
    final fromEnv = dotenv.maybeGet('SUPABASE_URL');
    if (fromEnv != null && fromEnv.isNotEmpty) return fromEnv;
    return const String.fromEnvironment('SUPABASE_URL', defaultValue: '');
  }

  static String get supabaseAnonKey {
    final fromEnv = dotenv.maybeGet('SUPABASE_ANON_KEY');
    if (fromEnv != null && fromEnv.isNotEmpty) return fromEnv;
    return const String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: '');
  }

  // Storage buckets
  static const String bucketPosts     = 'posts';
  static const String bucketAvatars   = 'avatars';
  static const String bucketChatMedia = 'chat-media';

  /// Deep-link URL Supabase redirects to after the user taps the
  /// password-reset email. Must be registered as a custom URL scheme
  /// in the Android intent filter + iOS Info.plist, AND added to the
  /// allow-list under Supabase → Authentication → URL Configuration.
  static const String passwordResetRedirect =
      'challengeapp://reset-password';

  // Local prefs keys
  static const String prefOnboardingDone = 'onboarding_done';

  // Pagination
  static const int feedPageSize = 20;

  // Validation
  static const int usernameMinLength = 3;
  static const int usernameMaxLength = 24;
  static const int passwordMinLength = 8;
}
