import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/models/challenge_model.dart';
import '../../../../shared/models/user_model.dart';
import '../../data/admin_repository.dart';

final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  return AdminRepository();
});

/// Free-form search string for the Users tab.
final adminUserQueryProvider = StateProvider<String>((ref) => '');

/// Toggle: show only banned users.
final adminBannedOnlyProvider = StateProvider<bool>((ref) => false);

class AdminUsersState {
  final List<UserModel> users;
  final String? cursor;
  final bool hasMore;
  final bool isLoading;
  final String? error;

  const AdminUsersState({
    this.users = const [],
    this.cursor,
    this.hasMore = true,
    this.isLoading = false,
    this.error,
  });

  AdminUsersState copyWith({
    List<UserModel>? users,
    String? cursor,
    bool clearCursor = false,
    bool? hasMore,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) {
    return AdminUsersState(
      users: users ?? this.users,
      cursor: clearCursor ? null : cursor ?? this.cursor,
      hasMore: hasMore ?? this.hasMore,
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : error ?? this.error,
    );
  }
}

final adminUsersProvider =
    StateNotifierProvider.autoDispose<AdminUsersNotifier, AdminUsersState>(
        (ref) {
  final q = ref.watch(adminUserQueryProvider);
  final banned = ref.watch(adminBannedOnlyProvider);
  return AdminUsersNotifier(
    repository: ref.watch(adminRepositoryProvider),
    query: q.isEmpty ? null : q,
    bannedOnly: banned,
  );
});

class AdminUsersNotifier extends StateNotifier<AdminUsersState> {
  static const pageSize = 50;

  final AdminRepository _repository;
  final String? _query;
  final bool _bannedOnly;

  AdminUsersNotifier({
    required AdminRepository repository,
    required String? query,
    required bool bannedOnly,
  })  : _repository = repository,
        _query = query,
        _bannedOnly = bannedOnly,
        super(const AdminUsersState()) {
    refresh();
  }

  Future<void> refresh() async {
    if (state.isLoading) return;
    state = state.copyWith(
      isLoading: true,
      clearCursor: true,
      clearError: true,
    );
    try {
      final users = await _repository.fetchUsers(
        query: _query,
        bannedOnly: _bannedOnly,
        limit: pageSize,
      );
      state = AdminUsersState(
        users: users,
        cursor: _cursorFor(users),
        hasMore: users.length == pageSize,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> loadMore() async {
    if (state.isLoading || !state.hasMore || state.cursor == null) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final users = await _repository.fetchUsers(
        query: _query,
        bannedOnly: _bannedOnly,
        cursor: state.cursor,
        limit: pageSize,
      );
      state = state.copyWith(
        users: [...state.users, ...users],
        cursor: _cursorFor(users),
        hasMore: users.length == pageSize,
        isLoading: false,
        clearError: true,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  String? _cursorFor(List<UserModel> users) {
    if (users.isEmpty) return state.cursor;
    final last = users.last;
    return AdminCursorCodec.encode(createdAt: last.createdAt, id: last.id);
  }
}

final adminChallengesProvider =
    FutureProvider.autoDispose<List<ChallengeModel>>((ref) {
  return ref.watch(adminRepositoryProvider).fetchChallenges();
});

final adminBlockedKeywordsProvider =
    FutureProvider.autoDispose<List<BlockedKeyword>>((ref) {
  return ref.watch(adminRepositoryProvider).fetchBlockedKeywords();
});

final adminLogsProvider = FutureProvider.autoDispose<List<AdminLog>>((ref) {
  return ref.watch(adminRepositoryProvider).fetchLogs();
});
