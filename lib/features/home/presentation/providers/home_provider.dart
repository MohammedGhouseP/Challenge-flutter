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
      final posts = await _repo.fetchFeedPosts();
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
    if (state.isLoading || !state.hasMore || state.posts.isEmpty) return;
    state = state.copyWith(isLoading: true);
    try {
      final last = state.posts.last;
      final more = await _repo.fetchFeedPosts(
        cursor: (sortKey: last.createdAt, id: last.id),
      );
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

  void removePost(String postId) {
    final next = state.posts.where((p) => p.id != postId).toList();
    if (next.length == state.posts.length) return;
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
    final next = [...state.posts]..[idx] = p.copyWith(
        likesCount: likes ?? p.likesCount,
        commentsCount: comments ?? p.commentsCount,
        sharesCount: shares ?? p.sharesCount,
      );
    state = state.copyWith(posts: next);
  }

  void _subscribeToRealtimeUpdates() {
    _channel = SupabaseService.client
        .channel('public:posts:home')
        .onPostgresChanges(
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
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: 'posts',
          callback: (payload) {
            final id = payload.oldRecord['id'] as String?;
            if (id == null || !mounted) return;
            removePost(id);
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

  /// Returns `true` on success, `false` when the change was rolled back —
  /// lets the caller surface failure feedback.
  Future<bool> toggle() async {
    if (state.busy) return false;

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
      return true;
    } catch (_) {
      // Rollback both flag and count.
      state = state.copyWith(isLiked: wasLiked, busy: false);
      feed.patchCounts(_post.id, likes: current.likesCount);
      return false;
    }
  }
}

final likeProvider =
    StateNotifierProvider.family<LikeController, LikeState, PostModel>(
  (ref, post) => LikeController(ref.watch(homeRepositoryProvider), ref, post),
);

// --------------------------------------------------------------------
// POLLS
// --------------------------------------------------------------------

class PollVoteState {
  final bool busy;
  final String? error;

  const PollVoteState({this.busy = false, this.error});

  PollVoteState copyWith({
    bool? busy,
    String? error,
    bool clearError = false,
  }) =>
      PollVoteState(
        busy: busy ?? this.busy,
        error: clearError ? null : (error ?? this.error),
      );
}

class PollVoteController extends StateNotifier<PollVoteState> {
  final HomeRepository _repo;
  final Ref _ref;
  final PostModel _post;

  PollVoteController(this._repo, this._ref, this._post)
      : super(const PollVoteState());

  Future<void> vote(String optionId) async {
    if (state.busy || _post.myPollVoteOptionId != null) return;
    state = state.copyWith(busy: true, clearError: true);
    try {
      final updated = await _repo.voteOnPoll(
        postId: _post.id,
        optionId: optionId,
      );
      _ref.read(feedPostsProvider.notifier).upsertPost(updated);
      state = state.copyWith(busy: false);
    } catch (e) {
      state = state.copyWith(busy: false, error: e.toString());
    }
  }
}

final pollVoteProvider =
    StateNotifierProvider.family<PollVoteController, PollVoteState, PostModel>(
  (ref, post) => PollVoteController(
    ref.watch(homeRepositoryProvider),
    ref,
    post,
  ),
);

// --------------------------------------------------------------------
// COMMENTS (per post)
// --------------------------------------------------------------------

class CommentsState {
  final List<CommentModel> comments;
  final bool isLoading;
  final bool isSending;
  final bool hasLoaded;
  final String? error;

  const CommentsState({
    this.comments = const [],
    this.isLoading = true,
    this.isSending = false,
    this.hasLoaded = false,
    this.error,
  });

  CommentsState copyWith({
    List<CommentModel>? comments,
    bool? isLoading,
    bool? isSending,
    bool? hasLoaded,
    String? error,
    bool clearError = false,
  }) {
    return CommentsState(
      comments: comments ?? this.comments,
      isLoading: isLoading ?? this.isLoading,
      isSending: isSending ?? this.isSending,
      hasLoaded: hasLoaded ?? this.hasLoaded,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class CommentsController extends StateNotifier<CommentsState> {
  final HomeRepository _repo;
  final Ref _ref;
  final PostModel _post;
  final Set<String> _likingCommentIds = <String>{};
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
      state = state.copyWith(
        comments: list,
        isLoading: false,
        hasLoaded: true,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> refresh() async {
    _loadedOnce = true;
    return _load();
  }

  Future<bool> add(String content, {CommentModel? parent}) async {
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
        parentCommentId: parent?.id,
        parentCommentOwnerId: parent?.userId,
      );
      if (parent == null) {
        state = state.copyWith(
          comments: [...state.comments, created],
          isSending: false,
        );
      } else {
        patchReplyCount(parent.id, 1);
        _ref.invalidate(
          commentRepliesProvider((post: _post, parentId: parent.id)),
        );
        state = state.copyWith(isSending: false);
      }
      _patchPostCommentsBy(1);
      return true;
    } catch (e) {
      state = state.copyWith(isSending: false, error: e.toString());
      return false;
    }
  }

  Future<bool> edit(CommentModel comment, String content) async {
    final trimmed = content.trim();
    if (trimmed.isEmpty) return false;
    if (trimmed == comment.content.trim()) return true;
    final idx = state.comments.indexWhere((c) => c.id == comment.id);
    if (idx == -1) return false;

    final previous = state.comments;
    final optimistic = comment.copyWith(
      content: trimmed,
      updatedAt: DateTime.now().toUtc(),
    );
    state = state.copyWith(
      comments: [...state.comments]..[idx] = optimistic,
      clearError: true,
    );

    try {
      final updated = await _repo.updateComment(
        commentId: comment.id,
        content: trimmed,
      );
      final freshIdx = state.comments.indexWhere((c) => c.id == comment.id);
      if (freshIdx != -1) {
        state = state.copyWith(
          comments: [...state.comments]..[freshIdx] = updated.copyWith(
              likesCount: state.comments[freshIdx].likesCount,
              isLiked: state.comments[freshIdx].isLiked,
            ),
        );
      }
      return true;
    } catch (e) {
      state = state.copyWith(comments: previous, error: e.toString());
      return false;
    }
  }

  Future<bool> delete(CommentModel comment) async {
    final idx = state.comments.indexWhere((c) => c.id == comment.id);
    if (idx == -1) return false;

    final previous = state.comments;
    final next = [...state.comments]..removeAt(idx);
    state = state.copyWith(comments: next, clearError: true);
    _patchPostCommentsBy(-(1 + comment.replyCount));

    try {
      await _repo.deleteComment(comment.id);
      return true;
    } catch (e) {
      state = state.copyWith(comments: previous, error: e.toString());
      _patchPostCommentsBy(1 + comment.replyCount);
      return false;
    }
  }

  void patchReplyCount(String parentId, int delta) {
    final idx = state.comments.indexWhere((c) => c.id == parentId);
    if (idx == -1) return;
    final current = state.comments[idx];
    final nextCount = (current.replyCount + delta).clamp(0, 1 << 30).toInt();
    state = state.copyWith(
      comments: [...state.comments]..[idx] =
          current.copyWith(replyCount: nextCount),
    );
  }

  Future<void> toggleLike(CommentModel comment) async {
    if (_likingCommentIds.contains(comment.id)) return;
    final idx = state.comments.indexWhere((c) => c.id == comment.id);
    if (idx == -1) return;
    _likingCommentIds.add(comment.id);

    final previous = state.comments;
    final current = state.comments[idx];
    final optimisticLiked = !current.isLiked;
    final optimisticCount = (current.likesCount + (optimisticLiked ? 1 : -1))
        .clamp(0, 1 << 30)
        .toInt();
    state = state.copyWith(
      comments: [...state.comments]..[idx] = current.copyWith(
          isLiked: optimisticLiked,
          likesCount: optimisticCount,
        ),
      clearError: true,
    );

    try {
      final liked = await _repo.toggleCommentLike(comment.id);
      final freshIdx = state.comments.indexWhere((c) => c.id == comment.id);
      if (freshIdx == -1) return;
      final fresh = state.comments[freshIdx];
      final expectedCount =
          (current.likesCount + (liked ? 1 : -1)).clamp(0, 1 << 30).toInt();
      state = state.copyWith(
        comments: [...state.comments]..[freshIdx] = fresh.copyWith(
            isLiked: liked,
            likesCount: expectedCount,
          ),
      );
    } catch (e) {
      state = state.copyWith(comments: previous, error: e.toString());
    } finally {
      _likingCommentIds.remove(comment.id);
    }
  }

  void _patchPostCommentsBy(int delta) {
    final feed = _ref.read(feedPostsProvider);
    final current = feed.posts.firstWhere(
      (post) => post.id == _post.id,
      orElse: () => _post,
    );
    final next = (current.commentsCount + delta).clamp(0, 1 << 30).toInt();
    _ref.read(feedPostsProvider.notifier).patchCounts(_post.id, comments: next);
  }
}

final commentsProvider =
    StateNotifierProvider.family<CommentsController, CommentsState, PostModel>(
  (ref, post) =>
      CommentsController(ref.watch(homeRepositoryProvider), ref, post),
);

typedef CommentRepliesArgs = ({PostModel post, String parentId});

class CommentRepliesController extends StateNotifier<CommentsState> {
  final HomeRepository _repo;
  final Ref _ref;
  final PostModel _post;
  final String _parentId;
  final Set<String> _likingCommentIds = <String>{};
  bool _loadedOnce = false;

  CommentRepliesController(this._repo, this._ref, this._post, this._parentId)
      : super(const CommentsState(isLoading: false));

  Future<void> ensureLoaded() async {
    if (_loadedOnce || state.isLoading) return;
    _loadedOnce = true;
    await refresh();
  }

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final replies = await _repo.fetchCommentReplies(_parentId);
      state = state.copyWith(
        comments: replies,
        isLoading: false,
        hasLoaded: true,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<bool> edit(CommentModel comment, String content) async {
    final trimmed = content.trim();
    if (trimmed.isEmpty || trimmed == comment.content.trim()) return true;
    final idx = state.comments.indexWhere((c) => c.id == comment.id);
    if (idx == -1) return false;

    final previous = state.comments;
    state = state.copyWith(
      comments: [...state.comments]..[idx] = comment.copyWith(
          content: trimmed,
          updatedAt: DateTime.now().toUtc(),
        ),
      clearError: true,
    );

    try {
      final updated = await _repo.updateComment(
        commentId: comment.id,
        content: trimmed,
      );
      final freshIdx = state.comments.indexWhere((c) => c.id == comment.id);
      if (freshIdx != -1) {
        final current = state.comments[freshIdx];
        state = state.copyWith(
          comments: [...state.comments]..[freshIdx] = updated.copyWith(
              likesCount: current.likesCount,
              isLiked: current.isLiked,
            ),
        );
      }
      return true;
    } catch (e) {
      state = state.copyWith(comments: previous, error: e.toString());
      return false;
    }
  }

  Future<bool> delete(CommentModel comment) async {
    final idx = state.comments.indexWhere((c) => c.id == comment.id);
    if (idx == -1) return false;

    final previous = state.comments;
    state = state.copyWith(
      comments: [...state.comments]..removeAt(idx),
      clearError: true,
    );
    _ref.read(commentsProvider(_post).notifier).patchReplyCount(_parentId, -1);
    _patchPostCommentsBy(-1);

    try {
      await _repo.deleteComment(comment.id);
      return true;
    } catch (e) {
      state = state.copyWith(comments: previous, error: e.toString());
      _ref.read(commentsProvider(_post).notifier).patchReplyCount(_parentId, 1);
      _patchPostCommentsBy(1);
      return false;
    }
  }

  Future<void> toggleLike(CommentModel comment) async {
    if (_likingCommentIds.contains(comment.id)) return;
    final idx = state.comments.indexWhere((c) => c.id == comment.id);
    if (idx == -1) return;
    _likingCommentIds.add(comment.id);

    final previous = state.comments;
    final current = state.comments[idx];
    final liked = !current.isLiked;
    final nextCount =
        (current.likesCount + (liked ? 1 : -1)).clamp(0, 1 << 30).toInt();
    state = state.copyWith(
      comments: [...state.comments]..[idx] =
          current.copyWith(isLiked: liked, likesCount: nextCount),
      clearError: true,
    );

    try {
      final serverLiked = await _repo.toggleCommentLike(comment.id);
      final freshIdx = state.comments.indexWhere((c) => c.id == comment.id);
      if (freshIdx == -1) return;
      final fresh = state.comments[freshIdx];
      final expected = (current.likesCount + (serverLiked ? 1 : -1))
          .clamp(0, 1 << 30)
          .toInt();
      state = state.copyWith(
        comments: [...state.comments]..[freshIdx] = fresh.copyWith(
            isLiked: serverLiked,
            likesCount: expected,
          ),
      );
    } catch (e) {
      state = state.copyWith(comments: previous, error: e.toString());
    } finally {
      _likingCommentIds.remove(comment.id);
    }
  }

  void _patchPostCommentsBy(int delta) {
    final feed = _ref.read(feedPostsProvider);
    final current = feed.posts.firstWhere(
      (post) => post.id == _post.id,
      orElse: () => _post,
    );
    final next = (current.commentsCount + delta).clamp(0, 1 << 30).toInt();
    _ref.read(feedPostsProvider.notifier).patchCounts(_post.id, comments: next);
  }
}

final commentRepliesProvider = StateNotifierProvider.family<
    CommentRepliesController, CommentsState, CommentRepliesArgs>(
  (ref, args) => CommentRepliesController(
    ref.watch(homeRepositoryProvider),
    ref,
    args.post,
    args.parentId,
  ),
);

// --------------------------------------------------------------------
// SAVED POSTS
// --------------------------------------------------------------------

final savedPostsProvider = StreamProvider<Set<String>>((ref) {
  return ref.watch(homeRepositoryProvider).watchSavedPostIds();
});

class SavePostState {
  final bool isSaved;
  final bool busy;

  const SavePostState({this.isSaved = false, this.busy = false});

  SavePostState copyWith({bool? isSaved, bool? busy}) => SavePostState(
        isSaved: isSaved ?? this.isSaved,
        busy: busy ?? this.busy,
      );
}

class SavePostController extends StateNotifier<SavePostState> {
  final HomeRepository _repo;
  final Ref _ref;
  final String _postId;

  SavePostController(this._repo, this._ref, this._postId)
      : super(const SavePostState()) {
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      final saved = await _repo.isSavedByCurrentUser(_postId);
      if (mounted) state = state.copyWith(isSaved: saved);
    } catch (_) {}
  }

  void sync(bool saved) {
    if (state.isSaved == saved) return;
    state = state.copyWith(isSaved: saved);
  }

  /// Returns `true` on success, `false` when the change was rolled back —
  /// lets the caller surface failure feedback.
  Future<bool> toggle() async {
    if (state.busy) return false;
    final previous = state.isSaved;
    state = state.copyWith(isSaved: !previous, busy: true);
    try {
      final saved = await _repo.toggleSave(_postId);
      state = state.copyWith(isSaved: saved, busy: false);
      _ref.invalidate(savedPostsProvider);
      _ref.invalidate(savedPostFeedProvider);
      return true;
    } catch (_) {
      state = state.copyWith(isSaved: previous, busy: false);
      return false;
    }
  }
}

final savePostProvider =
    StateNotifierProvider.family<SavePostController, SavePostState, String>(
  (ref, postId) {
    final controller = SavePostController(
      ref.watch(homeRepositoryProvider),
      ref,
      postId,
    );
    ref.listen<AsyncValue<Set<String>>>(
      savedPostsProvider,
      (_, next) {
        final ids = next.valueOrNull;
        if (ids != null) controller.sync(ids.contains(postId));
      },
      fireImmediately: true,
    );
    return controller;
  },
);

class SavedPostFeedState {
  final List<PostModel> posts;
  final bool isLoading;
  final bool hasMore;
  final String? error;

  const SavedPostFeedState({
    this.posts = const [],
    this.isLoading = false,
    this.hasMore = true,
    this.error,
  });

  SavedPostFeedState copyWith({
    List<PostModel>? posts,
    bool? isLoading,
    bool? hasMore,
    String? error,
    bool clearError = false,
  }) =>
      SavedPostFeedState(
        posts: posts ?? this.posts,
        isLoading: isLoading ?? this.isLoading,
        hasMore: hasMore ?? this.hasMore,
        error: clearError ? null : (error ?? this.error),
      );
}

class SavedPostFeedController extends StateNotifier<SavedPostFeedState> {
  final HomeRepository _repo;
  final Ref _ref;
  PostCursor? _cursor;

  SavedPostFeedController(this._repo, this._ref)
      : super(const SavedPostFeedState()) {
    refresh();
  }

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final page = await _repo.fetchSavedPosts();
      _cursor = page.next;
      state = SavedPostFeedState(
        posts: page.posts,
        isLoading: false,
        hasMore: page.next != null,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> loadMore() async {
    if (state.isLoading || !state.hasMore || _cursor == null) return;
    state = state.copyWith(isLoading: true);
    try {
      final page = await _repo.fetchSavedPosts(cursor: _cursor);
      _cursor = page.next;
      state = state.copyWith(
        posts: [...state.posts, ...page.posts],
        isLoading: false,
        hasMore: page.next != null,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<bool> unsave(PostModel post) async {
    final previous = state.posts;
    state = state.copyWith(
      posts: previous.where((p) => p.id != post.id).toList(),
      clearError: true,
    );
    try {
      await _repo.unsavePost(post.id);
      _ref.invalidate(savedPostsProvider);
      return true;
    } catch (e) {
      state = state.copyWith(posts: previous, error: e.toString());
      return false;
    }
  }
}

final savedPostFeedProvider =
    StateNotifierProvider<SavedPostFeedController, SavedPostFeedState>(
  (ref) => SavedPostFeedController(ref.watch(homeRepositoryProvider), ref),
);
