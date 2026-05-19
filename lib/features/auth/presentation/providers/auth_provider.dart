import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthException;

import '../../../../shared/models/user_model.dart';
import '../../data/auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository();
});

/// Streams the underlying Supabase auth state.
final authStateChangesProvider = StreamProvider<AuthState>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges();
});

/// True when there is a logged-in Supabase user.
final isAuthenticatedProvider = Provider<bool>((ref) {
  final state = ref.watch(authStateChangesProvider);
  return state.maybeWhen(
    data: (s) => s.session != null,
    orElse: () => Supabase.instance.client.auth.currentUser != null,
  );
});

/// Fetches the current user's profile from the database.
final currentProfileProvider = FutureProvider<UserModel?>((ref) async {
  ref.watch(authStateChangesProvider);
  return ref.watch(authRepositoryProvider).fetchCurrentProfile();
});

/// Holds transient auth-screen state (loading/error) so screens can react.
class AuthControllerState {
  final bool loading;
  final String? error;

  const AuthControllerState({this.loading = false, this.error});

  AuthControllerState copyWith({bool? loading, String? error, bool clearError = false}) {
    return AuthControllerState(
      loading: loading ?? this.loading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class AuthController extends StateNotifier<AuthControllerState> {
  final AuthRepository _repo;
  AuthController(this._repo) : super(const AuthControllerState());

  Future<bool> signIn({required String email, required String password}) async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      await _repo.signIn(email: email.trim(), password: password);
      state = const AuthControllerState();
      return true;
    } on AuthException catch (e) {
      state = AuthControllerState(error: e.message);
      return false;
    } finally {
      if (state.loading) state = state.copyWith(loading: false);
    }
  }

  Future<bool> signUp({
    required String username,
    required String email,
    required String password,
  }) async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final available = await _repo.isUsernameAvailable(username.trim());
      if (!available) {
        state = const AuthControllerState(error: 'That username is taken.');
        return false;
      }
      await _repo.signUp(
        email: email.trim(),
        password: password,
        username: username.trim(),
        displayName: username.trim(),
      );
      state = const AuthControllerState();
      return true;
    } on AuthException catch (e) {
      state = AuthControllerState(error: e.message);
      return false;
    } finally {
      if (state.loading) state = state.copyWith(loading: false);
    }
  }

  Future<bool> sendPasswordReset(String email) async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      await _repo.sendPasswordReset(email.trim());
      state = const AuthControllerState();
      return true;
    } on AuthException catch (e) {
      state = AuthControllerState(error: e.message);
      return false;
    } finally {
      if (state.loading) state = state.copyWith(loading: false);
    }
  }

  Future<void> signOut() => _repo.signOut();

  void clearError() => state = state.copyWith(clearError: true);
}

final authControllerProvider =
    StateNotifierProvider<AuthController, AuthControllerState>((ref) {
  return AuthController(ref.watch(authRepositoryProvider));
});
