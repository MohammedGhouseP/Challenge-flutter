import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_client.dart';
import '../../../shared/models/user_model.dart';

class AuthException implements Exception {
  final String message;
  AuthException(this.message);
  @override
  String toString() => message;
}

class AuthRepository {
  AuthRepository();

  SupabaseClient get _db => SupabaseService.client;
  GoTrueClient get _auth => SupabaseService.auth;

  Stream<AuthState> authStateChanges() => _auth.onAuthStateChange;

  User? get currentUser => _auth.currentUser;

  /// Returns true if [username] is available (no profile owns it).
  Future<bool> isUsernameAvailable(String username) async {
    final result = await _db
        .from('profiles')
        .select('id')
        .eq('username', username.toLowerCase())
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

  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) async {
    try {
      return await _auth.signInWithPassword(email: email, password: password);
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
    try {
      final response = await _auth.signUp(
        email: email,
        password: password,
        data: {
          'username': username.toLowerCase(),
          if (displayName != null) 'display_name': displayName,
        },
      );

      final userId = response.user?.id;
      if (userId != null) {
        await _db.from('profiles').upsert({
          'id': userId,
          'username': username.toLowerCase(),
          'display_name': displayName ?? username,
        }, onConflict: 'id');
      }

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
    try {
      await _auth.resetPasswordForEmail(email);
    } on AuthApiException catch (e) {
      throw AuthException(_friendlyAuthError(e));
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
}
