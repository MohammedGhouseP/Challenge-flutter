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

  /// Feed query. Visibility is enforced server-side by RLS, so we only
  /// have to order/paginate here.
  Future<List<PostModel>> fetchFeedPosts({
    int offset = 0,
    int limit = AppConstants.feedPageSize,
  }) async {
    final rows = await _db
        .from('posts')
        .select('*, profiles:user_id (*)')
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);

    return rows.map((row) => PostModel.fromJson(_normalize(row))).toList();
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
      await _safeNotify(
        recipientId: postOwnerId,
        type: 'like',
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
        .order('created_at', ascending: true);

    return rows.map((row) => CommentModel.fromJson(_normalize(row))).toList();
  }

  Future<List<CommentModel>> fetchPreviewComments(String postId) async {
    final rows = await _db
        .from('comments')
        .select('*, profiles:user_id (*)')
        .eq('post_id', postId)
        .order('created_at', ascending: false)
        .limit(1);

    return rows.map((row) => CommentModel.fromJson(_normalize(row))).toList();
  }

  Future<CommentModel> addComment({
    required String postId,
    required String postOwnerId,
    required String content,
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
          'content': cleanContent,
        })
        .select('*, profiles:user_id (*)')
        .single();

    if (postOwnerId != uid) {
      await _safeNotify(
        recipientId: postOwnerId,
        type: 'comment',
        postId: postId,
      );
    }
    return CommentModel.fromJson(_normalize(row));
  }

  Future<void> sharePost({
    required String postId,
    required String postOwnerId,
  }) async {
    final uid = _uid;
    if (uid == null) throw Exception('Not signed in');

    await _db.from('shares').insert({'user_id': uid, 'post_id': postId});

    if (postOwnerId != uid) {
      await _safeNotify(
        recipientId: postOwnerId,
        type: 'share',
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
        .select('*, profiles:user_id (*)')
        .single();

    return PostModel.fromJson(_normalize(row));
  }

  /// Fetch a single post (used by realtime updates to refresh counts).
  Future<PostModel?> fetchPost(String postId) async {
    final row = await _db
        .from('posts')
        .select('*, profiles:user_id (*)')
        .eq('id', postId)
        .maybeSingle();
    if (row == null) return null;
    return PostModel.fromJson(_normalize(row));
  }

  /// PostgREST returns the joined profile under the relationship name we
  /// chose ('profiles'). PostModel.fromJson already looks for 'profiles',
  /// but normalize anyway in case a future query uses a different alias.
  Map<String, dynamic> _normalize(Map<String, dynamic> row) {
    final profile = row['profiles'];
    if (profile is List && profile.isNotEmpty) {
      row['profiles'] = profile.first;
    }
    return row;
  }

  Future<void> _safeNotify({
    required String recipientId,
    required String type,
    required String postId,
  }) async {
    try {
      await _db.from('notifications').insert({
        'recipient_id': recipientId,
        'sender_id': _uid,
        'type': type,
        'post_id': postId,
      });
    } catch (_) {
      // Notifications are best-effort; never block the user action.
    }
  }
}
