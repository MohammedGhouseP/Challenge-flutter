import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/supabase/supabase_client.dart';
import '../../../../shared/models/challenge_model.dart';
import '../../../../shared/models/comment_model.dart';
import '../../../../shared/models/post_model.dart';
import '../../data/home_repository.dart';

final homeRepositoryProvider = Provider<HomeRepository>((ref) {
  return HomeRepository();
});

// --------------------------------------------------------------------
// FEED
// --------------------------------------------------------------------

class FeedState {
  final List<PostModel> posts;
  final bool isLoading;
  final bool hasMore;
  final String? error;

  const FeedState({
    this.posts = const [],
    this.isLoading = false,
    this.hasMore = true,
    this.error,
  });

  FeedState copyWith({
    List<PostModel>? posts,
    bool? isLoading,
    bool? hasMore,
    String? error,
    bool clearError = false,
  }) {
    return FeedState(
      posts: posts ?? this.posts,
      isLoading: isLoading ?? this.isLoading,
      hasMore: hasMore ?? this.hasMore,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class FeedController extends StateNotifier<FeedState> {
  final HomeRepository _repo;
  RealtimeChannel? _channel;

  FeedController(this._repo) : super(const FeedState()) {
    refresh();
    _subscribeToRealtimeUpdates();
  }

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final posts = await _repo.fetchFeedPosts(offset: 0);
      state = FeedState(
        posts: posts,
        isLoading: false,
        hasMore: posts.length == AppConstants.feedPageSize,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> loadMore() async {
    if (state.isLoading || !state.hasMore) return;
    state = state.copyWith(isLoading: true);
    try {
      final more = await _repo.fetchFeedPosts(offset: state.posts.length);
      state = state.copyWith(
        posts: [...state.posts, ...more],
        isLoading: false,
        hasMore: more.length == AppConstants.feedPageSize,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  /// Replace a single post in-place (used after counters update from realtime
  /// or after the user posts a comment / like and we re-fetch).
  void upsertPost(PostModel post) {
    final idx = state.posts.indexWhere((p) => p.id == post.id);
    if (idx == -1) return;
    final next = [...state.posts]..[idx] = post;
    state = state.copyWith(posts: next);
  }

  /// Local-only counter patch for optimistic UI without re-fetching.
  void patchCounts(
    String postId, {
    int? likes,
    int? comments,
    int? shares,
  }) {
    final idx = state.posts.indexWhere((p) => p.id == postId);
    if (idx == -1) return;
    final p = state.posts[idx];
    final next = [...state.posts]..[idx] = PostModel(
        id: p.id,
        userId: p.userId,
        type: p.type,
        caption: p.caption,
        challengeKeyword: p.challengeKeyword,
        challengeDefinitionId: p.challengeDefinitionId,
        mediaUrls: p.mediaUrls,
        mediaTypes: p.mediaTypes,
        visibility: p.visibility,
        likesCount: likes ?? p.likesCount,
        commentsCount: comments ?? p.commentsCount,
        sharesCount: shares ?? p.sharesCount,
        commentsDisabled: p.commentsDisabled,
        location: p.location,
        createdAt: p.createdAt,
        author: p.author,
      );
    state = state.copyWith(posts: next);
  }

  void _subscribeToRealtimeUpdates() {
    _channel =
        SupabaseService.client.channel('public:posts:home').onPostgresChanges(
              event: PostgresChangeEvent.update,
              schema: 'public',
              table: 'posts',
              callback: (payload) async {
                final id = payload.newRecord['id'] as String?;
                if (id == null) return;
                if (state.posts.indexWhere((p) => p.id == id) == -1) return;
                final fresh = await _repo.fetchPost(id);
                if (!mounted) return;
                if (fresh != null) upsertPost(fresh);
              },
            )..subscribe();
  }

  @override
  void dispose() {
    final ch = _channel;
    if (ch != null) {
      SupabaseService.client.removeChannel(ch);
    }
    super.dispose();
  }
}

final feedPostsProvider =
    StateNotifierProvider<FeedController, FeedState>((ref) {
  return FeedController(ref.watch(homeRepositoryProvider));
});

// --------------------------------------------------------------------
// CHALLENGES BAR
// --------------------------------------------------------------------

final challengesBarProvider = FutureProvider<List<ChallengeModel>>((ref) async {
  final repo = ref.watch(homeRepositoryProvider);
  return repo.fetchGrowingChallenges();
});

// --------------------------------------------------------------------
// LIKE STATE (per post)
// --------------------------------------------------------------------

class LikeState {
  final bool isLiked;
  final bool busy;

  const LikeState({this.isLiked = false, this.busy = false});

  LikeState copyWith({bool? isLiked, bool? busy}) => LikeState(
        isLiked: isLiked ?? this.isLiked,
        busy: busy ?? this.busy,
      );
}

class LikeController extends StateNotifier<LikeState> {
  final HomeRepository _repo;
  final Ref _ref;
  final PostModel _post;

  LikeController(this._repo, this._ref, this._post) : super(const LikeState()) {
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      final liked = await _repo.isLikedByCurrentUser(_post.id);
      if (mounted) state = state.copyWith(isLiked: liked);
    } catch (_) {}
  }

  Future<void> toggle() async {
    if (state.busy) return;

    final wasLiked = state.isLiked;
    final feed = _ref.read(feedPostsProvider.notifier);
    final current = _ref.read(feedPostsProvider).posts.firstWhere(
          (p) => p.id == _post.id,
          orElse: () => _post,
        );

    // Optimistic flip.
    state = state.copyWith(isLiked: !wasLiked, busy: true);
    final optimisticCount = current.likesCount + (wasLiked ? -1 : 1);
    feed.patchCounts(_post.id, likes: optimisticCount.clamp(0, 1 << 30));

    try {
      final liked = await _repo.toggleLike(
        postId: _post.id,
        postOwnerId: _post.userId,
      );
      state = state.copyWith(isLiked: liked, busy: false);
    } catch (_) {
      // Rollback both flag and count.
      state = state.copyWith(isLiked: wasLiked, busy: false);
      feed.patchCounts(_post.id, likes: current.likesCount);
    }
  }
}

final likeProvider =
    StateNotifierProvider.family<LikeController, LikeState, PostModel>(
  (ref, post) => LikeController(ref.watch(homeRepositoryProvider), ref, post),
);

// --------------------------------------------------------------------
// COMMENTS (per post)
// --------------------------------------------------------------------

class CommentsState {
  final List<CommentModel> comments;
  final bool isLoading;
  final bool isSending;
  final String? error;

  const CommentsState({
    this.comments = const [],
    this.isLoading = true,
    this.isSending = false,
    this.error,
  });

  CommentsState copyWith({
    List<CommentModel>? comments,
    bool? isLoading,
    bool? isSending,
    String? error,
    bool clearError = false,
  }) {
    return CommentsState(
      comments: comments ?? this.comments,
      isLoading: isLoading ?? this.isLoading,
      isSending: isSending ?? this.isSending,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class CommentsController extends StateNotifier<CommentsState> {
  final HomeRepository _repo;
  final Ref _ref;
  final PostModel _post;
  bool _loadedOnce = false;

  CommentsController(this._repo, this._ref, this._post)
      : super(const CommentsState(isLoading: false));

  /// Lazy: callers (e.g. the comment sheet) trigger the first load.
  /// Avoids N+1 fetches when the home feed renders many posts.
  Future<void> ensureLoaded() async {
    if (_loadedOnce || state.isLoading) return;
    _loadedOnce = true;
    await _load();
  }

  Future<void> _load() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final list = await _repo.fetchComments(_post.id);
      state = state.copyWith(comments: list, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> refresh() async {
    _loadedOnce = true;
    return _load();
  }

  Future<bool> add(String content) async {
    final trimmed = content.trim();
    if (trimmed.isEmpty || state.isSending) return false;
    if (_post.commentsDisabled) {
      state = state.copyWith(error: 'Comments are turned off for this post.');
      return false;
    }

    state = state.copyWith(isSending: true, clearError: true);
    try {
      final created = await _repo.addComment(
        postId: _post.id,
        postOwnerId: _post.userId,
        content: trimmed,
      );
      state = state.copyWith(
        comments: [...state.comments, created],
        isSending: false,
      );
      _ref
          .read(feedPostsProvider.notifier)
          .patchCounts(_post.id, comments: state.comments.length);
      return true;
    } catch (e) {
      state = state.copyWith(isSending: false, error: e.toString());
      return false;
    }
  }
}

final commentsProvider =
    StateNotifierProvider.family<CommentsController, CommentsState, PostModel>(
  (ref, post) =>
      CommentsController(ref.watch(homeRepositoryProvider), ref, post),
);
