import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../core/utils/input_sanitizer.dart';
import '../../../core/utils/rate_limiter.dart';
import '../../../shared/models/challenge_model.dart';
import '../../../shared/models/comment_model.dart';
import '../../../shared/models/post_model.dart';

class HomeRepository {
  HomeRepository();

  SupabaseClient get _db => SupabaseService.client;

  String? get _uid => SupabaseService.currentUserId;

  static const _postSelect = '*, profiles:user_id (*), '
      'post_tags!post_tags_post_id_fkey('
      'tagged_user:profiles!post_tags_tagged_user_id_fkey(*)'
      '), '
      'quoted_post:posts!posts_quoted_post_id_fkey('
      '*, profiles:user_id (*)'
      ')';

  /// Feed query. Visibility is enforced server-side by RLS, so we only
  /// have to order/paginate here. Keyset pagination on (created_at, id):
  /// pass [cursor] = the last post seen to fetch the next page. This stays
  /// O(limit) regardless of how deep the user scrolls, unlike OFFSET.
  Future<List<PostModel>> fetchFeedPosts({
    PostCursor? cursor,
    int limit = AppConstants.feedPageSize,
  }) async {
    final base = _db.from('posts').select(_postSelect);
    final filtered = cursor == null ? base : base.or(_keyset(cursor));
    final rows = await filtered
        .order('created_at', ascending: false)
        .order('id', ascending: false)
        .limit(limit);

    return _withPollVoteState(
      rows.map((row) => PostModel.fromJson(_normalize(row))).toList(),
    );
  }

  /// PostgREST or-filter implementing `(created_at, id) < (cursor.sortKey,
  /// cursor.id)` for a DESC, DESC keyset scan.
  static String _keyset(PostCursor cursor) {
    final ts = cursor.sortKey.toUtc().toIso8601String();
    return 'created_at.lt.$ts,and(created_at.eq.$ts,id.lt.${cursor.id})';
  }

  Future<List<ChallengeModel>> fetchGrowingChallenges({int limit = 10}) async {
    final rows = await _db
        .from('challenges')
        .select()
        .inFilter('stage', ['growing', 'trending'])
        .order('participant_count', ascending: false)
        .limit(limit);

    return rows.map<ChallengeModel>(ChallengeModel.fromJson).toList();
  }

  Future<bool> isLikedByCurrentUser(String postId) async {
    final uid = _uid;
    if (uid == null) return false;
    final row = await _db
        .from('likes')
        .select('id')
        .eq('user_id', uid)
        .eq('post_id', postId)
        .maybeSingle();
    return row != null;
  }

  /// Returns the new isLiked state. Triggers update like count + last_active.
  Future<bool> toggleLike({
    required String postId,
    required String postOwnerId,
  }) async {
    final uid = _uid;
    if (uid == null) throw Exception('Not signed in');

    if (!RateLimiter.check(RateLimiter.actionLikePost)) {
      throw const RateLimitException();
    }

    final existing = await _db
        .from('likes')
        .select('id')
        .eq('user_id', uid)
        .eq('post_id', postId)
        .maybeSingle();

    if (existing != null) {
      await _db.from('likes').delete().eq('id', existing['id'] as String);
      return false;
    }

    await _db.from('likes').insert({'user_id': uid, 'post_id': postId});

    if (postOwnerId != uid) {
      await _safeNotifyLike(
        recipientId: postOwnerId,
        postId: postId,
      );
    }
    return true;
  }

  Future<List<CommentModel>> fetchComments(String postId) async {
    final rows = await _db
        .from('comments')
        .select('*, profiles:user_id (*)')
        .eq('post_id', postId)
        .filter('parent_comment_id', 'is', null)
        .order('created_at', ascending: true);

    return _withCommentLikeState(
      rows.map((row) => CommentModel.fromJson(_normalize(row))).toList(),
    );
  }

  Future<List<CommentModel>> fetchPreviewComments(String postId) async {
    final rows = await _db
        .from('comments')
        .select('*, profiles:user_id (*)')
        .eq('post_id', postId)
        .filter('parent_comment_id', 'is', null)
        .order('created_at', ascending: false)
        .limit(1);

    return _withCommentLikeState(
      rows.map((row) => CommentModel.fromJson(_normalize(row))).toList(),
    );
  }

  Future<PostModel> updatePost({
    required String postId,
    required String? caption,
    required PostVisibility visibility,
  }) async {
    final uid = _uid;
    if (uid == null) throw Exception('Not signed in');

    final cleanCaption = InputSanitizer.sanitizeCaption(caption ?? '');
    final row = await _db
        .from('posts')
        .update({
          'caption': cleanCaption.isEmpty ? null : cleanCaption,
          'visibility': visibility.name,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', postId)
        .eq('user_id', uid)
        .select(_postSelect)
        .single();

    return _withPollVoteState([PostModel.fromJson(_normalize(row))])
        .then((posts) => posts.first);
  }

  Future<void> deletePost(String postId) async {
    final uid = _uid;
    if (uid == null) throw Exception('Not signed in');
    await _db.from('posts').delete().eq('id', postId).eq('user_id', uid);
  }

  Future<PostModel?> setPinnedPost({
    required String postId,
    required bool pinned,
  }) async {
    final uid = _uid;
    if (uid == null) throw Exception('Not signed in');
    await _db.rpc(
      'set_pinned_post',
      params: {'p_post_id': pinned ? postId : null},
    );
    return fetchPost(postId);
  }

  Future<CommentModel> addComment({
    required String postId,
    required String postOwnerId,
    required String content,
    String? parentCommentId,
    String? parentCommentOwnerId,
  }) async {
    final uid = _uid;
    if (uid == null) throw Exception('Not signed in');

    if (!RateLimiter.check(RateLimiter.actionAddComment)) {
      throw const RateLimitException();
    }

    final cleanContent = InputSanitizer.sanitizeText(content, maxLength: 500);
    if (cleanContent.isEmpty) {
      throw Exception('Comment cannot be empty');
    }

    final row = await _db
        .from('comments')
        .insert({
          'user_id': uid,
          'post_id': postId,
          'parent_comment_id': parentCommentId,
          'content': cleanContent,
        })
        .select('*, profiles:user_id (*)')
        .single();

    final commentId = row['id'] as String;
    if (parentCommentId != null && parentCommentOwnerId != null) {
      if (parentCommentOwnerId != uid) {
        await _safeNotifyCommentReply(
          recipientId: parentCommentOwnerId,
          postId: postId,
          commentId: commentId,
          parentCommentId: parentCommentId,
        );
      }
    } else if (postOwnerId != uid) {
      await _safeNotifyComment(
        recipientId: postOwnerId,
        postId: postId,
        commentId: commentId,
      );
    }
    return CommentModel.fromJson(_normalize(row));
  }

  Future<List<CommentModel>> fetchCommentReplies(String commentId) async {
    final rows = await _db
        .from('comments')
        .select('*, profiles:user_id (*)')
        .eq('parent_comment_id', commentId)
        .order('created_at', ascending: true);

    return _withCommentLikeState(
      rows.map((row) => CommentModel.fromJson(_normalize(row))).toList(),
    );
  }

  Future<CommentModel> updateComment({
    required String commentId,
    required String content,
  }) async {
    final uid = _uid;
    if (uid == null) throw Exception('Not signed in');

    final cleanContent = InputSanitizer.sanitizeText(content, maxLength: 500);
    if (cleanContent.isEmpty) {
      throw Exception('Comment cannot be empty');
    }

    final row = await _db
        .from('comments')
        .update({
          'content': cleanContent,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', commentId)
        .eq('user_id', uid)
        .select('*, profiles:user_id (*)')
        .single();

    return CommentModel.fromJson(_normalize(row));
  }

  Future<void> deleteComment(String commentId) async {
    final uid = _uid;
    if (uid == null) throw Exception('Not signed in');
    await _db.from('comments').delete().eq('id', commentId).eq('user_id', uid);
  }

  Future<bool> toggleCommentLike(String commentId) async {
    final uid = _uid;
    if (uid == null) throw Exception('Not signed in');

    final existing = await _db
        .from('comment_likes')
        .select('id')
        .eq('user_id', uid)
        .eq('comment_id', commentId)
        .maybeSingle();

    if (existing != null) {
      await _db
          .from('comment_likes')
          .delete()
          .eq('id', existing['id'] as String);
      return false;
    }

    await _db.from('comment_likes').insert({
      'user_id': uid,
      'comment_id': commentId,
    });
    return true;
  }

  Future<bool> isSavedByCurrentUser(String postId) async {
    final uid = _uid;
    if (uid == null) return false;
    final row = await _db
        .from('saved_posts')
        .select('id')
        .eq('user_id', uid)
        .eq('post_id', postId)
        .maybeSingle();
    return row != null;
  }

  Stream<Set<String>> watchSavedPostIds() {
    final uid = _uid;
    if (uid == null) return Stream.value(const <String>{});

    return _db
        .from('saved_posts')
        .stream(primaryKey: ['id'])
        .eq('user_id', uid)
        .map((rows) =>
            rows.map((row) => row['post_id']).whereType<String>().toSet());
  }

  /// Returns the new saved state.
  Future<bool> toggleSave(String postId) async {
    final uid = _uid;
    if (uid == null) throw Exception('Not signed in');

    final existing = await _db
        .from('saved_posts')
        .select('id')
        .eq('user_id', uid)
        .eq('post_id', postId)
        .maybeSingle();

    if (existing != null) {
      await _db.from('saved_posts').delete().eq('id', existing['id'] as String);
      return false;
    }

    await _db.from('saved_posts').insert({
      'user_id': uid,
      'post_id': postId,
    });
    return true;
  }

  Future<void> unsavePost(String postId) async {
    final uid = _uid;
    if (uid == null) throw Exception('Not signed in');
    await _db
        .from('saved_posts')
        .delete()
        .eq('user_id', uid)
        .eq('post_id', postId);
  }

  /// Saved tab, keyset-paginated on (saved_at, saved_posts.id). [next] is
  /// null when the last page has been reached. The cursor id is the
  /// saved_posts row id (not the post id), so it is returned explicitly.
  Future<({List<PostModel> posts, PostCursor? next})> fetchSavedPosts({
    PostCursor? cursor,
    int limit = AppConstants.feedPageSize,
  }) async {
    final uid = _uid;
    if (uid == null) throw Exception('Not signed in');

    final base = _db
        .from('saved_posts')
        .select('id, saved_at, posts:post_id ($_postSelect)')
        .eq('user_id', uid);
    final filtered = cursor == null
        ? base
        : base.or(
            'saved_at.lt.${cursor.sortKey.toUtc().toIso8601String()},'
            'and(saved_at.eq.${cursor.sortKey.toUtc().toIso8601String()},'
            'id.lt.${cursor.id})',
          );
    final rows = await filtered
        .order('saved_at', ascending: false)
        .order('id', ascending: false)
        .limit(limit);

    final posts = rows
        .map((row) => row['posts'])
        .whereType<Map<String, dynamic>>()
        .map((row) => PostModel.fromJson(_normalize(row)))
        .toList();
    final withState = await _withPollVoteState(posts);

    PostCursor? next;
    if (rows.length == limit && rows.isNotEmpty) {
      final lastRow = rows.last;
      final savedAt = DateTime.tryParse(lastRow['saved_at'] as String? ?? '');
      final savedId = lastRow['id'] as String?;
      if (savedAt != null && savedId != null) {
        next = (sortKey: savedAt, id: savedId);
      }
    }
    return (posts: withState, next: next);
  }

  Future<void> sharePost({
    required String postId,
    required String postOwnerId,
  }) async {
    final uid = _uid;
    if (uid == null) throw Exception('Not signed in');

    await _db.from('shares').insert({'user_id': uid, 'post_id': postId});

    if (postOwnerId != uid) {
      await _safeNotifyShare(
        recipientId: postOwnerId,
        postId: postId,
      );
    }
  }

  /// Re-uses an existing post's media as a new challenge entry.
  Future<PostModel> sendAsChallenge({
    required PostModel original,
    required String keyword,
    required PostVisibility visibility,
  }) async {
    final uid = _uid;
    if (uid == null) throw Exception('Not signed in');

    final k = InputSanitizer.sanitizeChallengeKeyword(keyword);
    if (k.isEmpty) {
      throw Exception(
        'Challenge keyword must be 3–30 chars: letters, numbers, "_".',
      );
    }

    final row = await _db
        .from('posts')
        .insert({
          'user_id': uid,
          'type': 'challenge',
          'caption': original.caption,
          'challenge_keyword': k,
          'media_urls': original.mediaUrls.isNotEmpty
              ? [original.mediaUrls.first]
              : <String>[],
          'media_types': original.mediaTypes.isNotEmpty
              ? [original.mediaTypes.first.name]
              : <String>[],
          'visibility': visibility.name,
        })
        .select(_postSelect)
        .single();

    return PostModel.fromJson(_normalize(row));
  }

  /// Fetch a single post (used by realtime updates to refresh counts).
  Future<PostModel?> fetchPost(String postId) async {
    final row = await _db
        .from('posts')
        .select(_postSelect)
        .eq('id', postId)
        .maybeSingle();
    if (row == null) return null;
    final posts =
        await _withPollVoteState([PostModel.fromJson(_normalize(row))]);
    return posts.first;
  }

  Future<PostModel> voteOnPoll({
    required String postId,
    required String optionId,
  }) async {
    final uid = _uid;
    if (uid == null) throw Exception('Not signed in');
    final nextOptions = await _db.rpc(
      'vote_on_poll',
      params: {'p_post_id': postId, 'p_option_id': optionId},
    );
    final options = (nextOptions as List<dynamic>)
        .whereType<Map>()
        .map(
            (item) => PollOptionModel.fromJson(Map<String, dynamic>.from(item)))
        .toList();
    final post = await fetchPost(postId);
    if (post == null) throw Exception('Post not found');
    return post.copyWith(
      pollOptions: options,
      myPollVoteOptionId: optionId,
    );
  }

  Future<List<CommentModel>> _withCommentLikeState(
    List<CommentModel> comments,
  ) async {
    final uid = _uid;
    if (uid == null || comments.isEmpty) return comments;
    final ids = comments.map((comment) => comment.id).toList();
    final rows = await _db
        .from('comment_likes')
        .select('comment_id')
        .eq('user_id', uid)
        .inFilter('comment_id', ids);
    final likedIds =
        rows.map((row) => row['comment_id']).whereType<String>().toSet();
    return comments
        .map((comment) => comment.copyWith(
              isLiked: likedIds.contains(comment.id),
            ))
        .toList();
  }

  Future<List<PostModel>> _withPollVoteState(List<PostModel> posts) async {
    final uid = _uid;
    final pollPostIds = posts
        .where((post) => post.pollOptions.isNotEmpty)
        .map((post) => post.id)
        .toList();
    if (uid == null || pollPostIds.isEmpty) return posts;

    final rows = await _db
        .from('poll_votes')
        .select('post_id, option_id')
        .eq('user_id', uid)
        .inFilter('post_id', pollPostIds);
    final votes = <String, String>{};
    for (final row in rows) {
      final postId = row['post_id'] as String?;
      final optionId = row['option_id'] as String?;
      if (postId != null && optionId != null) votes[postId] = optionId;
    }
    return posts
        .map((post) => post.copyWith(myPollVoteOptionId: votes[post.id]))
        .toList();
  }

  /// PostgREST returns the joined profile under the relationship name we
  /// chose ('profiles'). PostModel.fromJson already looks for 'profiles',
  /// but normalize anyway in case a future query uses a different alias.
  Map<String, dynamic> _normalize(Map<String, dynamic> row) {
    final profile = row['profiles'];
    if (profile is List && profile.isNotEmpty) {
      row['profiles'] = profile.first;
    }
    final quoted = row['quoted_post'];
    if (quoted is Map<String, dynamic>) {
      final quotedProfile = quoted['profiles'];
      if (quotedProfile is List && quotedProfile.isNotEmpty) {
        quoted['profiles'] = quotedProfile.first;
      }
    }
    return row;
  }

  Future<void> _safeNotifyLike({
    required String recipientId,
    required String postId,
  }) async {
    try {
      await _db.rpc('insert_like_notification', params: {
        'p_recipient_id': recipientId,
        'p_post_id': postId,
      });
    } catch (_) {
      // Notifications are best-effort; never block the user action.
    }
  }

  Future<void> _safeNotifyComment({
    required String recipientId,
    required String postId,
    required String commentId,
  }) async {
    try {
      await _db.rpc('insert_comment_notification', params: {
        'p_recipient_id': recipientId,
        'p_post_id': postId,
        'p_comment_id': commentId,
      });
    } catch (_) {
      // Notifications are best-effort; never block the user action.
    }
  }

  Future<void> _safeNotifyCommentReply({
    required String recipientId,
    required String postId,
    required String commentId,
    required String parentCommentId,
  }) async {
    try {
      await _db.rpc('insert_comment_reply_notification', params: {
        'p_recipient_id': recipientId,
        'p_post_id': postId,
        'p_comment_id': commentId,
        'p_parent_comment_id': parentCommentId,
      });
    } catch (_) {
      // Notifications are best-effort; never block the user action.
    }
  }

  Future<void> _safeNotifyShare({
    required String recipientId,
    required String postId,
  }) async {
    try {
      await _db.rpc('insert_share_notification', params: {
        'p_recipient_id': recipientId,
        'p_post_id': postId,
      });
    } catch (_) {
      // Notifications are best-effort; never block the user action.
    }
  }
}
