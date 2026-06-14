import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthException;

import '../../../../core/analytics/analytics_service.dart';
import '../../../../core/utils/secure_storage_service.dart';
import '../../../../core/notifications/push_notification_service.dart';
import '../../../../shared/models/user_model.dart';
import '../../../admin/presentation/providers/admin_provider.dart';
import '../../../admin/presentation/providers/reports_provider.dart';
import '../../../chat/presentation/providers/chat_provider.dart';
import '../../../challenges/providers/challenges_provider.dart' as structured;
import '../../../explore/presentation/providers/explore_provider.dart';
import '../../../home/presentation/providers/home_provider.dart';
import '../../../profile/presentation/providers/profile_provider.dart';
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

  AuthControllerState copyWith(
      {bool? loading, String? error, bool clearError = false}) {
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
      final response =
          await _repo.signIn(email: email.trim(), password: password);
      await PushNotificationService.registerForCurrentUser();
      await _identifyAuthedUser(response.user);
      await AnalyticsService.capture('login_completed');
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
      final response = await _repo.signUp(
        email: email.trim(),
        password: password,
        username: username.trim(),
        displayName: username.trim(),
      );
      await PushNotificationService.registerForCurrentUser();
      await _identifyAuthedUser(response.user);
      await AnalyticsService.capture('signup_completed');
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

  /// Sets the new password using the recovery session. Returns true on
  /// success so the screen can navigate / show a snackbar.
  Future<bool> updatePasswordAfterRecovery(String newPassword) async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      await _repo.updatePasswordAfterRecovery(newPassword);
      state = const AuthControllerState();
      return true;
    } on AuthException catch (e) {
      state = AuthControllerState(error: e.message);
      return false;
    } finally {
      if (state.loading) state = state.copyWith(loading: false);
    }
  }

  Future<bool> signInWithGoogle() async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final response = await _repo.signInWithGoogle();
      await _identifyAuthedUser(response.user);
      await AnalyticsService.capture('login_completed');
      state = const AuthControllerState();
      return true;
    } on AuthException catch (e) {
      state = AuthControllerState(error: e.message);
      return false;
    } finally {
      if (state.loading) state = state.copyWith(loading: false);
    }
  }

  Future<bool> signInWithApple() async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final response = await _repo.signInWithApple();
      await _identifyAuthedUser(response.user);
      await AnalyticsService.capture('login_completed');
      state = const AuthControllerState();
      return true;
    } on AuthException catch (e) {
      state = AuthControllerState(error: e.message);
      return false;
    } finally {
      if (state.loading) state = state.copyWith(loading: false);
    }
  }

  /// Full-power logout. Sign out of Supabase, wipe secure storage,
  /// drop sensitive SharedPreferences keys, and let the caller
  /// invalidate Riverpod providers + reset navigation.
  Future<void> signOut() async {
    await PushNotificationService.unregisterCurrentUser();
    try {
      await _repo.signOut();
    } catch (_) {
      // Ignore — we still want to clear local state below.
    }
    try {
      await SecureStorageService.clear();
    } catch (_) {}
    try {
      final prefs = await SharedPreferences.getInstance();
      // Drop anything that could be PII-adjacent. Keep purely-UI
      // prefs (theme, onboarding) so the experience doesn't reset.
      final keys = prefs.getKeys().where((k) =>
          k.startsWith('user_') ||
          k.startsWith('cache_') ||
          k.startsWith('draft_'));
      for (final k in keys) {
        await prefs.remove(k);
      }
    } catch (_) {}
    await AnalyticsService.capture('logout');
    await AnalyticsService.reset();
  }

  void clearError() => state = state.copyWith(clearError: true);

  Future<void> _identifyAuthedUser(User? user) async {
    final authedUser = user ?? _repo.currentUser;
    if (authedUser == null) return;
    UserModel? profile;
    try {
      profile = await _repo.fetchProfile(authedUser.id);
    } catch (_) {}
    await AnalyticsService.identify(
      userId: authedUser.id,
      username: profile?.username,
    );
  }
}

final authControllerProvider =
    StateNotifierProvider<AuthController, AuthControllerState>((ref) {
  return AuthController(ref.watch(authRepositoryProvider));
});

/// Drops every user-scoped cache so the next user signing in on the
/// same device can't briefly see the previous user's feed, chats, or
/// notifications. Call after [AuthController.signOut].
void clearUserScopedCaches(WidgetRef ref) {
  // Profile
  ref.invalidate(myProfileProvider);
  ref.invalidate(notificationPreferencesProvider);
  ref.invalidate(blockedUsersProvider);
  ref.invalidate(suggestedUsersProvider);
  ref.invalidate(notificationsProvider);
  ref.invalidate(unreadNotificationCountProvider);
  // Home feed
  ref.invalidate(feedPostsProvider);
  ref.invalidate(challengesBarProvider);
  // Explore
  ref.invalidate(explorePostsProvider);
  ref.invalidate(trendingChallengesProvider);
  ref.invalidate(growingChallengesProvider);
  ref.invalidate(searchQueryProvider);
  // Chat
  ref.invalidate(chatListProvider);
  ref.invalidate(unreadCountProvider);
  // Structured challenges
  ref.invalidate(structured.discoverableChallengesProvider);
  ref.invalidate(structured.unifiedChallengesProvider);
  ref.invalidate(structured.trendingChallengesProvider);
  ref.invalidate(structured.challengeSearchProvider);
  ref.invalidate(structured.challengeDetailProvider);
  ref.invalidate(structured.challengeParticipantsProvider);
  ref.invalidate(structured.myChallengeParticipantProvider);
  ref.invalidate(structured.challengeSubmissionsProvider);
  ref.invalidate(structured.challengeVotesProvider);
  ref.invalidate(structured.challengeCallsProvider);
  ref.invalidate(structured.linkedHashtagPostsProvider);
  ref.invalidate(structured.joinChallengeProvider);
  ref.invalidate(structured.submitProofProvider);
  ref.invalidate(structured.createChallengeProvider);
  // Admin
  ref.invalidate(adminUsersProvider);
  ref.invalidate(adminChallengesProvider);
  ref.invalidate(adminBlockedKeywordsProvider);
  ref.invalidate(adminLogsProvider);
  ref.invalidate(reportsProvider);
  ref.invalidate(pendingReportsCountProvider);
}

/// Resolves the right landing route after a successful auth event.
/// Admins go to `/admin`; everyone else goes to `/home`. Falls back to
/// `/home` if the profile lookup fails — the redirect inside go_router
/// already protects unauthenticated access, so a fallback is safe.
Future<String> resolveAuthedLanding(AuthRepository repo) async {
  try {
    final profile = await repo.fetchCurrentProfile();
    if (profile == null) return '/onboarding';
    if (profile.deletionScheduledAt != null) {
      await repo.cancelScheduledAccountDeletion();
    }
    if (!profile.onboardingComplete) return '/onboarding';
    if (profile.isAdmin) return '/admin';
  } catch (_) {
    // Network blip or profile missing — default landing.
  }
  return '/home';
}
