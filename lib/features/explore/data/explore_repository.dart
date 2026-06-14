import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_client.dart';
import '../../../core/utils/input_sanitizer.dart';
import '../../../core/utils/rate_limiter.dart';
import '../../../shared/models/challenge_model.dart';
import '../../../shared/models/post_model.dart';
import '../../../shared/models/user_model.dart';
import '../../../shared/utils/search_utils.dart';

class ExploreRepository {
  ExploreRepository();

  SupabaseClient get _db => SupabaseService.client;
  String? get _uid => SupabaseService.currentUserId;
  static const _postSelect = '*, profiles:user_id (*), '
      'post_tags!post_tags_post_id_fkey('
      'tagged_user:profiles!post_tags_tagged_user_id_fkey(*)'
      '), '
      'quoted_post:posts!posts_quoted_post_id_fkey('
      '*, profiles:user_id (*)'
      ')';

  // ------------------------------------------------------------------
  // POSTS
  // ------------------------------------------------------------------

  Future<List<PostModel>> fetchExplorePosts({
    int offset = 0,
    int limit = 9,
  }) async {
    final rows = await _db.rpc(
      'fn_explore_posts',
      params: {'p_offset': offset, 'p_limit': limit},
    ) as List<dynamic>;

    return rows
        .cast<Map<String, dynamic>>()
        .map(_normalizeProfiles)
        .map(PostModel.fromJson)
        .toList();
  }

  Future<List<PostModel>> fetchChallengePosts(
    String keyword, {
    int offset = 0,
    int limit = 21,
  }) async {
    final safeKeyword = sanitizeSearchQuery(keyword);
    final rows = await _db
        .from('posts')
        .select(_postSelect)
        .eq('type', 'challenge')
        .ilike('challenge_keyword', safeKeyword)
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);

    return rows.map((r) => PostModel.fromJson(_normalizeProfiles(r))).toList();
  }

  Future<List<PostModel>> fetchSimilarPosts(
    PostModel source, {
    int offset = 0,
    int limit = 20,
  }) async {
    // Challenge → match by keyword.
    if (source.type == PostType.challenge && source.challengeKeyword != null) {
      final safeKeyword = sanitizeSearchQuery(source.challengeKeyword!);
      final rows = await _db
          .from('posts')
          .select(_postSelect)
          .ilike('challenge_keyword', safeKeyword)
          .neq('id', source.id)
          .order('created_at', ascending: false)
          .range(offset, offset + limit - 1);
      return rows
          .map((r) => PostModel.fromJson(_normalizeProfiles(r)))
          .toList();
    }

    // Regular → same user OR overlapping hashtags from caption.
    final hashtags = _extractHashtags(source.caption ?? '');
    final filters = <String>[
      'user_id.eq.${source.userId}',
      ...hashtags.map((h) => 'caption.ilike.%23${sanitizeSearchQuery(h)}%'),
    ];

    final builder = _db
        .from('posts')
        .select(_postSelect)
        .or(filters.join(','))
        .neq('id', source.id);

    final rows = await builder
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);
    return rows.map((r) => PostModel.fromJson(_normalizeProfiles(r))).toList();
  }

  // ------------------------------------------------------------------
  // CHALLENGES
  // ------------------------------------------------------------------

  Future<List<ChallengeModel>> fetchTrendingChallenges({int limit = 10}) async {
    final rows = await _db
        .from('challenges')
        .select()
        .eq('stage', 'trending')
        .order('participant_count', ascending: false)
        .limit(limit);
    return rows.map<ChallengeModel>(ChallengeModel.fromJson).toList();
  }

  Future<List<ChallengeModel>> fetchGrowingChallenges({int limit = 10}) async {
    final rows = await _db
        .from('challenges')
        .select()
        .eq('stage', 'growing')
        .order('participant_count', ascending: false)
        .limit(limit);
    return rows.map<ChallengeModel>(ChallengeModel.fromJson).toList();
  }

  Future<ChallengeModel?> fetchChallengeByKeyword(String keyword) async {
    final safeKeyword = sanitizeSearchQuery(keyword);
    final row = await _db
        .from('challenges')
        .select()
        .ilike('keyword', safeKeyword)
        .maybeSingle();
    if (row == null) return null;
    return ChallengeModel.fromJson(row);
  }

  Future<int> countChallengePosts(String keyword) async {
    final safeKeyword = sanitizeSearchQuery(keyword);
    final rows = await _db
        .from('posts')
        .select('id')
        .eq('type', 'challenge')
        .ilike('challenge_keyword', safeKeyword)
        .count(CountOption.exact);
    return rows.count;
  }

  // ------------------------------------------------------------------
  // SEARCH
  // ------------------------------------------------------------------

  Future<List<UserModel>> searchUsers(String query, {int limit = 10}) async {
    final cleaned = InputSanitizer.sanitizeText(query, maxLength: 60);
    if (cleaned.isEmpty) return const [];
    if (!RateLimiter.check(RateLimiter.actionSearch)) {
      throw const RateLimitException();
    }
    final safe = sanitizeSearchQuery(cleaned);
    if (safe.isEmpty) return const [];
    final pattern = '%$safe%';
    final rows = await _db
        .from('profiles')
        .select()
        .or('username.ilike.$pattern,display_name.ilike.$pattern')
        .limit(limit);
    return rows.map<UserModel>(UserModel.fromJson).toList();
  }

  Future<List<ChallengeModel>> searchHashtags(String query,
      {int limit = 20}) async {
    var raw = query.trim();
    if (raw.startsWith('#')) raw = raw.substring(1);
    raw = sanitizeSearchQuery(
      InputSanitizer.sanitizeText(raw, maxLength: 30),
      maxLength: 30,
    );
    if (raw.isEmpty) return const [];
    final rows = await _db
        .from('challenges')
        .select()
        .ilike('keyword', '%$raw%')
        .order('participant_count', ascending: false)
        .limit(limit);
    return rows.map<ChallengeModel>(ChallengeModel.fromJson).toList();
  }

  // ------------------------------------------------------------------
  // FOLLOW
  // ------------------------------------------------------------------

  Future<bool> isFollowing(String otherUserId) async {
    final uid = _uid;
    if (uid == null || uid == otherUserId) return false;
    final row = await _db
        .from('follows')
        .select('id')
        .eq('follower_id', uid)
        .eq('following_id', otherUserId)
        .maybeSingle();
    return row != null;
  }

  /// Returns the new follow state.
  Future<bool> toggleFollow(String otherUserId) async {
    final uid = _uid;
    if (uid == null) throw Exception('Not signed in');
    if (uid == otherUserId) return false;

    if (!RateLimiter.check(RateLimiter.actionFollowUser)) {
      throw const RateLimitException();
    }

    final existing = await _db
        .from('follows')
        .select('id')
        .eq('follower_id', uid)
        .eq('following_id', otherUserId)
        .maybeSingle();

    if (existing != null) {
      await _db.from('follows').delete().eq('id', existing['id'] as String);
      return false;
    }
    await _db.from('follows').insert({
      'follower_id': uid,
      'following_id': otherUserId,
    });
    try {
      await _db.rpc('insert_follow_notification', params: {
        'p_recipient_id': otherUserId,
      });
    } catch (_) {}
    return true;
  }

  // ------------------------------------------------------------------
  // Internals
  // ------------------------------------------------------------------

  Map<String, dynamic> _normalizeProfiles(Map<String, dynamic> row) {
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

  static final _hashtagRegex = RegExp(r'#(\w+)');
  List<String> _extractHashtags(String text) =>
      _hashtagRegex.allMatches(text).map((m) => m.group(1)!).toList();
}
