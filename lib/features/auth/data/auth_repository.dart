import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../core/utils/input_sanitizer.dart';
import '../../../shared/models/user_model.dart';

class AuthException implements Exception {
  final String message;
  AuthException(this.message);
  @override
  String toString() => message;
}

class AuthRepository {
  AuthRepository({SupabaseClient? client, GoTrueClient? auth})
      : _clientOverride = client,
        _authOverride = auth;

  final SupabaseClient? _clientOverride;
  final GoTrueClient? _authOverride;

  SupabaseClient get _db => _clientOverride ?? SupabaseService.client;
  GoTrueClient get _auth => _authOverride ?? SupabaseService.auth;

  Stream<AuthState> authStateChanges() => _auth.onAuthStateChange;

  User? get currentUser => _auth.currentUser;

  /// Returns true if [username] is available (no profile owns it).
  Future<bool> isUsernameAvailable(String username) async {
    final cleaned = InputSanitizer.sanitizeUsername(username);
    if (cleaned.isEmpty) return false;
    final result = await _db
        .from('profiles')
        .select('id')
        .eq('username', cleaned)
        .limit(1)
        .maybeSingle();
    return result == null;
  }

  Future<UserModel?> fetchProfile(String userId) async {
    final result =
        await _db.from('profiles').select().eq('id', userId).maybeSingle();
    if (result == null) return null;
    return UserModel.fromJson(result);
  }

  Future<UserModel?> fetchCurrentProfile() async {
    final id = _auth.currentUser?.id;
    if (id == null) return null;
    return fetchProfile(id);
  }

  Future<void> cancelScheduledAccountDeletion() async {
    try {
      await _db.rpc('cancel_account_deletion');
    } on PostgrestException catch (e) {
      throw AuthException(e.message);
    }
  }

  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    if (!InputSanitizer.validateEmail(cleanEmail)) {
      throw AuthException('Enter a valid email address.');
    }
    try {
      return await _auth.signInWithPassword(
        email: cleanEmail,
        password: password,
      );
    } on AuthApiException catch (e) {
      throw AuthException(_friendlyAuthError(e));
    } catch (_) {
      throw AuthException('Something went wrong. Please try again.');
    }
  }

  /// Creates auth user. The DB trigger `handle_new_user` writes the matching
  /// row in `profiles` using `username` from user metadata. We also issue an
  /// upsert with display_name as a safety net.
  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String username,
    String? displayName,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    if (!InputSanitizer.validateEmail(cleanEmail)) {
      throw AuthException('Enter a valid email address.');
    }
    final cleanUsername = InputSanitizer.sanitizeUsername(username);
    if (cleanUsername.isEmpty) {
      throw AuthException(
        'Username must be 3–30 chars: letters, numbers, "_" or "." (no leading or repeating).',
      );
    }
    final cleanDisplay = displayName == null
        ? null
        : InputSanitizer.sanitizeText(displayName, maxLength: 50);
    try {
      final response = await _auth.signUp(
        email: cleanEmail,
        password: password,
        data: {
          'username': cleanUsername,
          if (cleanDisplay != null && cleanDisplay.isNotEmpty)
            'display_name': cleanDisplay,
        },
      );

      // The `handle_new_user` SECURITY DEFINER trigger creates the matching
      // profiles row from this metadata. We must NOT insert/upsert it from
      // the client: when email confirmation is enabled, signUp returns no
      // session, so auth.uid() is null and the profiles INSERT RLS check
      // ("new row violates row-level security policy") fails. The trigger is
      // the single source of truth; onboarding repairs the row if missing.
      return response;
    } on AuthApiException catch (e) {
      throw AuthException(_friendlyAuthError(e));
    } on PostgrestException catch (e) {
      throw AuthException(e.message);
    } catch (_) {
      throw AuthException('Could not create account. Please try again.');
    }
  }

  Future<void> sendPasswordReset(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (!InputSanitizer.validateEmail(cleanEmail)) {
      throw AuthException('Enter a valid email address.');
    }
    try {
      await _auth.resetPasswordForEmail(
        cleanEmail,
        redirectTo: AppConstants.passwordResetRedirect,
      );
    } on AuthApiException catch (e) {
      throw AuthException(_friendlyAuthError(e));
    }
  }

  /// Sets a new password using the temporary session established by the
  /// recovery deep link. Call this from the reset-password screen.
  Future<void> updatePasswordAfterRecovery(String newPassword) async {
    try {
      await _auth.updateUser(UserAttributes(password: newPassword));
    } on AuthApiException catch (e) {
      throw AuthException(_friendlyAuthError(e));
    } catch (_) {
      throw AuthException('Could not update password. Please try again.');
    }
  }

  Future<AuthResponse> signInWithGoogle() async {
    try {
      final webClientId = AppConstants.googleWebClientId;
      final iosClientId = AppConstants.googleIosClientId;
      if (webClientId.isEmpty || iosClientId.isEmpty) {
        throw AuthException('Google sign-in is not configured.');
      }

      final googleSignIn = GoogleSignIn(
        clientId: iosClientId,
        serverClientId: webClientId,
      );
      final googleUser = await googleSignIn.signIn();
      if (googleUser == null) throw AuthException('Sign-in canceled.');

      final googleAuth = await googleUser.authentication;
      final idToken = googleAuth.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw AuthException('Google sign-in did not return an ID token.');
      }

      return await _auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: googleAuth.accessToken,
      );
    } on AuthApiException catch (e) {
      throw AuthException(_friendlyAuthError(e));
    } on AuthException {
      rethrow;
    } catch (_) {
      throw AuthException('Could not complete Google sign-in.');
    }
  }

  Future<AuthResponse> signInWithApple() async {
    try {
      final rawNonce = _auth.generateRawNonce();
      final hashedNonce = _sha256ofString(rawNonce);
      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
        nonce: hashedNonce,
      );
      final idToken = credential.identityToken;
      if (idToken == null || idToken.isEmpty) {
        throw AuthException('Apple sign-in did not return an ID token.');
      }

      return await _auth.signInWithIdToken(
        provider: OAuthProvider.apple,
        idToken: idToken,
        nonce: rawNonce,
      );
    } on AuthApiException catch (e) {
      throw AuthException(_friendlyAuthError(e));
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) {
        throw AuthException('Sign-in canceled.');
      }
      throw AuthException(e.message);
    } on AuthException {
      rethrow;
    } catch (_) {
      throw AuthException('Could not complete Apple sign-in.');
    }
  }

  Future<void> signOut() async {
    await _auth.signOut();
  }

  String _friendlyAuthError(AuthApiException e) {
    final msg = e.message.toLowerCase();
    if (msg.contains('invalid login')) return 'Wrong email or password.';
    if (msg.contains('email not confirmed')) {
      return 'Please confirm your email before logging in.';
    }
    if (msg.contains('user already registered')) {
      return 'An account with this email already exists.';
    }
    if (msg.contains('password')) return e.message;
    return e.message;
  }

  String _sha256ofString(String input) {
    final bytes = utf8.encode(input);
    final digest = sha256.convert(bytes);
    return digest.toString();
  }
}
