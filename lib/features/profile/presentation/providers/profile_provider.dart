import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthException;

import '../../../../core/supabase/supabase_client.dart';
import '../../../../shared/models/notification_model.dart';
import '../../../../shared/models/post_model.dart';
import '../../../../shared/models/user_model.dart';
import '../../data/profile_repository.dart';

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return ProfileRepository();
});

final notificationPreferencesProvider =
    StreamProvider<Map<String, bool>>((ref) {
  return ref.watch(profileRepositoryProvider).watchNotificationPreferences();
});

final blockedUsersProvider = FutureProvider<List<UserModel>>((ref) {
  return ref.watch(profileRepositoryProvider).fetchBlockedUsers();
});

class SuggestedUsersState {
  final List<UserModel> users;
  final bool isLoading;
  final String? error;

  const SuggestedUsersState({
    this.users = const [],
    this.isLoading = false,
    this.error,
  });

  SuggestedUsersState copyWith({
    List<UserModel>? users,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) =>
      SuggestedUsersState(
        users: users ?? this.users,
        isLoading: isLoading ?? this.isLoading,
        error: clearError ? null : (error ?? this.error),
      );
}

class SuggestedUsersController extends StateNotifier<SuggestedUsersState> {
  final ProfileRepository _repo;
  final Ref _ref;

  SuggestedUsersController(this._repo, this._ref)
      : super(const SuggestedUsersState(isLoading: true)) {
    refresh();
  }

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final users = await _repo.fetchSuggestedUsers();
      state = SuggestedUsersState(users: users, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> follow(UserModel user) async {
    final previous = state.users;
    state = state.copyWith(
      users: previous.where((item) => item.id != user.id).toList(),
      clearError: true,
    );
    try {
      await _repo.toggleFollow(user.id);
      _ref.invalidate(myProfileProvider);
      _ref.invalidate(userProfileProvider(user.id));
    } catch (e) {
      state = state.copyWith(users: previous, error: e.toString());
    }
  }
}

final suggestedUsersProvider =
    StateNotifierProvider<SuggestedUsersController, SuggestedUsersState>((ref) {
  return SuggestedUsersController(
    ref.watch(profileRepositoryProvider),
    ref,
  );
});

// --------------------------------------------------------------------
// PROFILE FETCHERS
// --------------------------------------------------------------------

final myProfileProvider = FutureProvider<UserModel>((ref) async {
  return ref.watch(profileRepositoryProvider).fetchMyProfile();
});

final userProfileProvider =
    FutureProvider.family<UserModel, String>((ref, userId) async {
  return ref.watch(profileRepositoryProvider).fetchProfile(userId);
});

// --------------------------------------------------------------------
// POSTS BY USER + TYPE
// --------------------------------------------------------------------

final userPostsProvider =
    FutureProvider.family<List<PostModel>, ({String userId, PostType type})>(
        (ref, args) async {
  return ref
      .watch(profileRepositoryProvider)
      .fetchUserPosts(args.userId, type: args.type);
});

// --------------------------------------------------------------------
// FOLLOWERS / FOLLOWING
// --------------------------------------------------------------------

final followersProvider =
    FutureProvider.family<List<UserModel>, String>((ref, userId) async {
  return ref.watch(profileRepositoryProvider).fetchFollowers(userId);
});

final followingProvider =
    FutureProvider.family<List<UserModel>, String>((ref, userId) async {
  return ref.watch(profileRepositoryProvider).fetchFollowing(userId);
});

class IsFollowingState {
  final bool isFollowing;
  final bool busy;
  const IsFollowingState({this.isFollowing = false, this.busy = false});

  IsFollowingState copyWith({bool? isFollowing, bool? busy}) =>
      IsFollowingState(
        isFollowing: isFollowing ?? this.isFollowing,
        busy: busy ?? this.busy,
      );
}

class IsFollowingController extends StateNotifier<IsFollowingState> {
  IsFollowingController(this._repo, this._ref, this._userId)
      : super(const IsFollowingState()) {
    _load();
  }

  final ProfileRepository _repo;
  final Ref _ref;
  final String _userId;

  Future<void> _load() async {
    try {
      final v = await _repo.isFollowing(_userId);
      if (mounted) state = state.copyWith(isFollowing: v);
    } catch (_) {}
  }

  /// Returns `true` on success, `false` when the change was rolled back —
  /// lets the caller surface failure feedback (matching [unfollow]).
  Future<bool> toggle() async {
    if (state.busy) return false;
    final prev = state.isFollowing;
    state = state.copyWith(isFollowing: !prev, busy: true);
    try {
      final result = await _repo.toggleFollow(_userId);
      state = state.copyWith(isFollowing: result, busy: false);
      // Invalidate counts.
      _ref.invalidate(userProfileProvider(_userId));
      _ref.invalidate(myProfileProvider);
      _ref.invalidate(followersProvider(_userId));
      return true;
    } catch (_) {
      state = state.copyWith(isFollowing: prev, busy: false);
      return false;
    }
  }

  Future<bool> unfollow() async {
    if (state.busy || !state.isFollowing) return false;
    state = state.copyWith(isFollowing: false, busy: true);
    try {
      await _repo.unfollowUser(_userId);
      state = state.copyWith(isFollowing: false, busy: false);
      _ref.invalidate(userProfileProvider(_userId));
      _ref.invalidate(myProfileProvider);
      _ref.invalidate(followersProvider(_userId));
      return true;
    } catch (_) {
      state = state.copyWith(isFollowing: true, busy: false);
      return false;
    }
  }
}

final isFollowingProvider = StateNotifierProvider.family<IsFollowingController,
    IsFollowingState, String>((ref, userId) {
  return IsFollowingController(
      ref.watch(profileRepositoryProvider), ref, userId);
});

// --------------------------------------------------------------------
// NOTIFICATIONS
// --------------------------------------------------------------------

class NotificationsState {
  final List<NotificationModel> notifications;
  final Map<String, PostModel> postsById;
  final bool isLoading;
  final String? error;

  const NotificationsState({
    this.notifications = const [],
    this.postsById = const {},
    this.isLoading = true,
    this.error,
  });

  NotificationsState copyWith({
    List<NotificationModel>? notifications,
    Map<String, PostModel>? postsById,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) =>
      NotificationsState(
        notifications: notifications ?? this.notifications,
        postsById: postsById ?? this.postsById,
        isLoading: isLoading ?? this.isLoading,
        error: clearError ? null : (error ?? this.error),
      );
}

class NotificationsController extends StateNotifier<NotificationsState> {
  NotificationsController(this._repo, this._ref)
      : super(const NotificationsState()) {
    refresh();
    _subscribe();
  }

  final ProfileRepository _repo;
  final Ref _ref;
  RealtimeChannel? _channel;

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final list = await _repo.fetchNotifications();
      final postIds = list.map((n) => n.postId).whereType<String>().toSet();
      final posts = await _repo.fetchPostsByIds(postIds);
      state = NotificationsState(
        notifications: list,
        postsById: posts,
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> markAllRead() async {
    final updated = state.notifications
        .map((n) => NotificationModel(
              id: n.id,
              recipientId: n.recipientId,
              senderId: n.senderId,
              type: n.type,
              postId: n.postId,
              challengeId: n.challengeId,
              challengeTitle: n.challengeTitle,
              isRead: true,
              createdAt: n.createdAt,
              sender: n.sender,
            ))
        .toList();
    state = state.copyWith(notifications: updated);
    await _repo.markAllNotificationsRead();
    _ref.invalidate(unreadNotificationCountProvider);
  }

  Future<void> markRead(String id) async {
    final updated = state.notifications.map((n) {
      if (n.id != id) return n;
      return NotificationModel(
        id: n.id,
        recipientId: n.recipientId,
        senderId: n.senderId,
        type: n.type,
        postId: n.postId,
        challengeId: n.challengeId,
        challengeTitle: n.challengeTitle,
        isRead: true,
        createdAt: n.createdAt,
        sender: n.sender,
      );
    }).toList();
    state = state.copyWith(notifications: updated);
    await _repo.markNotificationRead(id);
    _ref.invalidate(unreadNotificationCountProvider);
  }

  void _subscribe() {
    final uid = SupabaseService.currentUserId;
    if (uid == null) return;
    _channel =
        SupabaseService.client.channel('notifications:$uid').onPostgresChanges(
              event: PostgresChangeEvent.insert,
              schema: 'public',
              table: 'notifications',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'recipient_id',
                value: uid,
              ),
              callback: (_) {
                // Cheap: refresh the list and bell badge.
                refresh();
                _ref.invalidate(unreadNotificationCountProvider);
              },
            )..subscribe();
  }

  @override
  void dispose() {
    final ch = _channel;
    if (ch != null) SupabaseService.client.removeChannel(ch);
    super.dispose();
  }
}

final notificationsProvider =
    StateNotifierProvider<NotificationsController, NotificationsState>((ref) {
  return NotificationsController(ref.watch(profileRepositoryProvider), ref);
});

final unreadNotificationCountProvider = FutureProvider<int>((ref) async {
  return ref.watch(profileRepositoryProvider).fetchUnreadNotificationCount();
});

// --------------------------------------------------------------------
// IN-APP BANNER STREAM
// --------------------------------------------------------------------
//
// Emits a NotificationModel whenever a new notification arrives for the
// signed-in user. MainShell listens to this and slides a top banner in.
// --------------------------------------------------------------------

final notificationBannerStreamProvider =
    StreamProvider<NotificationModel>((ref) {
  final uid = SupabaseService.currentUserId;
  if (uid == null) return const Stream.empty();

  final controller = StreamController<NotificationModel>();

  final channel = SupabaseService.client
      .channel('notifications:banner:$uid')
      .onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'notifications',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'recipient_id',
          value: uid,
        ),
        callback: (payload) async {
          final id = payload.newRecord['id'] as String?;
          if (id == null) return;
          try {
            final row = await SupabaseService.client
                .from('notifications')
                .select('*, profiles:sender_id (*)')
                .eq('id', id)
                .maybeSingle();
            if (row == null) return;
            final n = NotificationModel.fromJson(_inlineProfile(row));
            if (!controller.isClosed) controller.add(n);
          } catch (_) {}
        },
      )..subscribe();

  ref.onDispose(() async {
    await SupabaseService.client.removeChannel(channel);
    await controller.close();
  });

  return controller.stream;
});

Map<String, dynamic> _inlineProfile(Map<String, dynamic> row) {
  final p = row['profiles'];
  if (p is List && p.isNotEmpty) {
    row['profiles'] = p.first;
  }
  return row;
}
