import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/models/challenge_model.dart';
import '../../../../shared/models/post_model.dart';
import '../../../../shared/models/user_model.dart';
import '../../data/explore_repository.dart';

final exploreRepositoryProvider = Provider<ExploreRepository>((ref) {
  return ExploreRepository();
});

// --------------------------------------------------------------------
// EXPLORE POSTS GRID
// --------------------------------------------------------------------

class ExploreFeedState {
  final List<PostModel> posts;
  final bool isLoading;
  final bool hasMore;
  final String? error;

  const ExploreFeedState({
    this.posts = const [],
    this.isLoading = false,
    this.hasMore = true,
    this.error,
  });

  ExploreFeedState copyWith({
    List<PostModel>? posts,
    bool? isLoading,
    bool? hasMore,
    String? error,
    bool clearError = false,
  }) =>
      ExploreFeedState(
        posts: posts ?? this.posts,
        isLoading: isLoading ?? this.isLoading,
        hasMore: hasMore ?? this.hasMore,
        error: clearError ? null : (error ?? this.error),
      );
}

class ExploreFeedController extends StateNotifier<ExploreFeedState> {
  ExploreFeedController(this._repo) : super(const ExploreFeedState()) {
    refresh();
  }

  final ExploreRepository _repo;
  static const _pageSize = 9;

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final posts = await _repo.fetchExplorePosts(offset: 0, limit: _pageSize);
      state = ExploreFeedState(
        posts: posts,
        isLoading: false,
        hasMore: posts.length == _pageSize,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> loadMore() async {
    if (state.isLoading || !state.hasMore) return;
    state = state.copyWith(isLoading: true);
    try {
      final more = await _repo.fetchExplorePosts(
          offset: state.posts.length, limit: _pageSize);
      state = state.copyWith(
        posts: [...state.posts, ...more],
        isLoading: false,
        hasMore: more.length == _pageSize,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }
}

final explorePostsProvider =
    StateNotifierProvider<ExploreFeedController, ExploreFeedState>((ref) {
  return ExploreFeedController(ref.watch(exploreRepositoryProvider));
});

// --------------------------------------------------------------------
// CHALLENGES
// --------------------------------------------------------------------

final trendingChallengesProvider =
    FutureProvider<List<ChallengeModel>>((ref) async {
  return ref.watch(exploreRepositoryProvider).fetchTrendingChallenges();
});

final growingChallengesProvider =
    FutureProvider<List<ChallengeModel>>((ref) async {
  return ref.watch(exploreRepositoryProvider).fetchGrowingChallenges();
});

// --------------------------------------------------------------------
// SEARCH
// --------------------------------------------------------------------

final searchQueryProvider = StateProvider<String>((ref) => '');

/// Emits the search query 400ms after the user stops typing. Auto-dispose
/// + onDispose ensures the prior timer cancels when the query updates.
final debouncedSearchQueryProvider =
    FutureProvider.autoDispose<String>((ref) async {
  final raw = ref.watch(searchQueryProvider);

  final completer = Completer<String>();
  final timer = Timer(const Duration(milliseconds: 400), () {
    if (!completer.isCompleted) completer.complete(raw);
  });
  ref.onDispose(() {
    timer.cancel();
    if (!completer.isCompleted) completer.complete(raw);
  });

  return completer.future;
});

enum SearchResultsKind { idle, users, hashtags }

class SearchResults {
  final SearchResultsKind kind;
  final String query;
  final List<UserModel> users;
  final List<ChallengeModel> hashtags;

  const SearchResults({
    required this.kind,
    required this.query,
    this.users = const [],
    this.hashtags = const [],
  });

  static const empty = SearchResults(kind: SearchResultsKind.idle, query: '');
}

final searchResultsProvider =
    FutureProvider.autoDispose<SearchResults>((ref) async {
  final query = await ref.watch(debouncedSearchQueryProvider.future);
  final trimmed = query.trim();
  if (trimmed.isEmpty) return SearchResults.empty;

  final repo = ref.watch(exploreRepositoryProvider);
  if (trimmed.startsWith('#')) {
    final list = await repo.searchHashtags(trimmed);
    return SearchResults(
      kind: SearchResultsKind.hashtags,
      query: trimmed,
      hashtags: list,
    );
  }
  final list = await repo.searchUsers(trimmed);
  return SearchResults(
    kind: SearchResultsKind.users,
    query: trimmed,
    users: list,
  );
});

// --------------------------------------------------------------------
// FOLLOW STATE (per other user)
// --------------------------------------------------------------------

class FollowState {
  final bool isFollowing;
  final bool busy;
  const FollowState({this.isFollowing = false, this.busy = false});

  FollowState copyWith({bool? isFollowing, bool? busy}) => FollowState(
        isFollowing: isFollowing ?? this.isFollowing,
        busy: busy ?? this.busy,
      );
}

class FollowController extends StateNotifier<FollowState> {
  FollowController(this._repo, this._userId) : super(const FollowState()) {
    _load();
  }
  final ExploreRepository _repo;
  final String _userId;

  Future<void> _load() async {
    try {
      final following = await _repo.isFollowing(_userId);
      if (mounted) state = state.copyWith(isFollowing: following);
    } catch (_) {}
  }

  /// Returns `true` on success, `false` when the change was rolled back —
  /// lets the caller surface failure feedback.
  Future<bool> toggle() async {
    if (state.busy) return false;
    final prev = state.isFollowing;
    state = state.copyWith(isFollowing: !prev, busy: true);
    try {
      final result = await _repo.toggleFollow(_userId);
      state = state.copyWith(isFollowing: result, busy: false);
      return true;
    } catch (_) {
      state = state.copyWith(isFollowing: prev, busy: false);
      return false;
    }
  }
}

final followStateProvider =
    StateNotifierProvider.family<FollowController, FollowState, String>(
  (ref, userId) => FollowController(
    ref.watch(exploreRepositoryProvider),
    userId,
  ),
);

// --------------------------------------------------------------------
// SIMILAR POSTS (modal viewer)
// --------------------------------------------------------------------

final similarPostsProvider =
    FutureProvider.family<List<PostModel>, PostModel>((ref, source) async {
  return ref.watch(exploreRepositoryProvider).fetchSimilarPosts(source);
});

// --------------------------------------------------------------------
// CHALLENGE DETAIL
// --------------------------------------------------------------------

class ChallengeDetailData {
  final ChallengeModel? challenge;
  final List<PostModel> posts;
  final int totalPosts;
  const ChallengeDetailData({
    this.challenge,
    this.posts = const [],
    this.totalPosts = 0,
  });
}

final challengeDetailProvider =
    FutureProvider.family<ChallengeDetailData, String>((ref, keyword) async {
  final repo = ref.watch(exploreRepositoryProvider);
  final results = await Future.wait([
    repo.fetchChallengeByKeyword(keyword),
    repo.fetchChallengePosts(keyword, limit: 30),
    repo.countChallengePosts(keyword),
  ]);
  return ChallengeDetailData(
    challenge: results[0] as ChallengeModel?,
    posts: results[1] as List<PostModel>,
    totalPosts: results[2] as int,
  );
});
