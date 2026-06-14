import 'package:image_picker/image_picker.dart';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/analytics/analytics_service.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../core/utils/input_sanitizer.dart';
import '../../../core/utils/rate_limiter.dart';
import '../../../shared/models/notification_model.dart';
import '../../../shared/models/post_model.dart';
import '../../../shared/models/user_model.dart';
import '../../../shared/utils/search_utils.dart';
import '../../challenges/data/challenge_models.dart';

class ProfileException implements Exception {
  final String message;
  ProfileException(this.message);
  @override
  String toString() => message;
}

class ProfileRepository {
  ProfileRepository();

  static const _avatarBucket = AppConstants.bucketAvatars;
  static const _postSelect = '*, profiles:user_id (*), '
      'post_tags!post_tags_post_id_fkey('
      'tagged_user:profiles!post_tags_tagged_user_id_fkey(*)'
      '), '
      'quoted_post:posts!posts_quoted_post_id_fkey('
      '*, profiles:user_id (*)'
      ')';
  static const _challengeSelect = '*, '
      'creator:profiles!challenge_definitions_creator_id_fkey(*), '
      'winner_submission:challenge_submissions!challenge_definitions_winner_submission_id_fkey('
      '*, user:profiles!challenge_submissions_user_id_fkey(*)'
      '), '
      'participant_count:challenge_participants!challenge_participants_challenge_id_fkey(count), '
      'submission_count:challenge_submissions!challenge_submissions_challenge_id_fkey(count)';

  SupabaseClient get _db => SupabaseService.client;
  String? get _uid => SupabaseService.currentUserId;

  // ------------------------------------------------------------------
  // PROFILES
  // ------------------------------------------------------------------

  Future<UserModel> fetchProfile(String userId) async {
    final row =
        await _db.from('profiles').select().eq('id', userId).maybeSingle();
    if (row == null) throw ProfileException('Profile not found');
    return UserModel.fromJson(row);
  }

  Future<UserModel> fetchMyProfile() async {
    final uid = _uid;
    if (uid == null) throw ProfileException('Not signed in');
    return fetchProfile(uid);
  }

  Stream<Map<String, bool>> watchNotificationPreferences() {
    final uid = _uid;
    if (uid == null) {
      return Stream.value(defaultNotificationPreferences);
    }
    return _db
        .from('profiles')
        .stream(primaryKey: ['id'])
        .eq('id', uid)
        .map((rows) {
          final raw =
              rows.isEmpty ? null : rows.first['notification_preferences'];
          return _preferencesFromJson(raw);
        });
  }

  Future<void> updateNotificationPreference(String key, bool value) async {
    final uid = _uid;
    if (uid == null) throw ProfileException('Not signed in');
    final profile = await fetchMyProfile();
    final prefs = {
      ...defaultNotificationPreferences,
      ...profile.notificationPreferences,
      key: value,
    };
    await _db
        .from('profiles')
        .update({'notification_preferences': prefs}).eq('id', uid);
  }

  Future<void> updateNotificationPreferences(Map<String, bool> prefs) async {
    final uid = _uid;
    if (uid == null) throw ProfileException('Not signed in');
    await _db.from('profiles').update({
      'notification_preferences': {
        ...defaultNotificationPreferences,
        ...prefs,
      },
    }).eq('id', uid);
  }

  Future<bool> isUsernameAvailable(String username,
      {required String currentUserId}) async {
    final cleaned = InputSanitizer.sanitizeUsername(username);
    if (cleaned.isEmpty) return false;
    final row = await _db
        .from('profiles')
        .select('id')
        .ilike('username', sanitizeSearchQuery(cleaned))
        .neq('id', currentUserId)
        .maybeSingle();
    return row == null;
  }

  Future<UserModel> updateProfile({
    String? displayName,
    String? bio,
    String? websiteUrl,
    String? username,
    XFile? avatarFile,
    bool? isPrivate,
    List<String>? interests,
  }) async {
    final uid = _uid;
    if (uid == null) throw ProfileException('Not signed in');

    String? avatarUrl;
    if (avatarFile != null) {
      avatarUrl = await _uploadAvatar(uid, avatarFile);
    }

    final patch = <String, dynamic>{};
    if (displayName != null) {
      patch['display_name'] =
          InputSanitizer.sanitizeText(displayName, maxLength: 50);
    }
    if (bio != null) {
      patch['bio'] = InputSanitizer.sanitizeText(bio, maxLength: 160);
    }
    if (websiteUrl != null) {
      final cleaned = _normalizeWebsiteUrl(websiteUrl);
      patch['website_url'] = cleaned.isEmpty ? null : cleaned;
    }
    if (username != null) {
      final cleaned = InputSanitizer.sanitizeUsername(username);
      if (cleaned.isEmpty) {
        throw ProfileException(
          'Username must be 3–30 chars: letters, numbers, "_" or "." (no leading or repeating).',
        );
      }
      patch['username'] = cleaned;
    }
    if (avatarUrl != null) patch['avatar_url'] = avatarUrl;
    if (isPrivate != null) patch['is_private'] = isPrivate;
    if (interests != null) patch['interests'] = _cleanInterests(interests);

    if (patch.isEmpty) return fetchMyProfile();

    try {
      final row = await _db
          .from('profiles')
          .update(patch)
          .eq('id', uid)
          .select()
          .single();
      return UserModel.fromJson(row);
    } on PostgrestException catch (e) {
      throw ProfileException(e.message);
    }
  }

  Future<String> _uploadAvatar(String uid, XFile file) async {
    final length = await file.length();
    if (!InputSanitizer.validateFileBytes(length, maxMB: 10)) {
      throw ProfileException('Avatar must be smaller than 10MB');
    }
    final sourceName = file.name.isNotEmpty ? file.name : file.path;
    final ext = p.extension(sourceName).toLowerCase().replaceFirst('.', '');
    final safeExt = ext.isEmpty ? 'jpg' : ext;
    const allowed = ['jpg', 'jpeg', 'png', 'gif', 'webp', 'heic', 'heif'];
    if (!allowed.contains(safeExt)) {
      throw ProfileException('Avatar must be an image');
    }
    final bytes = await file.readAsBytes();
    final header = bytes.length > 16 ? bytes.sublist(0, 16) : bytes;
    final sniffed = lookupMimeType(sourceName, headerBytes: header);
    if (sniffed != null && !sniffed.startsWith('image/')) {
      throw ProfileException('Avatar must be an image');
    }
    final path = '$uid/avatar.$safeExt';
    final contentType = sniffed ?? 'image/jpeg';

    try {
      await _db.storage.from(_avatarBucket).uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: contentType, upsert: true),
          );
    } on StorageException catch (e) {
      throw ProfileException(e.message);
    }
    // Bust the CDN cache by appending an updated_at param.
    final base = _db.storage.from(_avatarBucket).getPublicUrl(path);
    return '$base?v=${DateTime.now().millisecondsSinceEpoch}';
  }

  Future<void> removeAvatar() async {
    final uid = _uid;
    if (uid == null) throw ProfileException('Not signed in');
    await _db.from('profiles').update({'avatar_url': null}).eq('id', uid);
  }

  Future<UserModel> completeOnboarding({
    required String displayName,
    required List<String> interests,
    XFile? avatarFile,
  }) async {
    final uid = _uid;
    if (uid == null) throw ProfileException('Not signed in');
    final cleanDisplay =
        InputSanitizer.sanitizeText(displayName, maxLength: 50);
    final cleanInterests = _cleanInterests(interests);
    if (cleanInterests.isEmpty) {
      throw ProfileException('Pick at least one interest');
    }

    await _ensureProfileRow(cleanDisplay);

    String? avatarUrl;
    if (avatarFile != null) {
      avatarUrl = await _uploadAvatar(uid, avatarFile);
    }

    try {
      final row = await _db
          .from('profiles')
          .update({
            'display_name': cleanDisplay.isEmpty ? null : cleanDisplay,
            'interests': cleanInterests,
            'onboarding_complete': true,
            if (avatarUrl != null) 'avatar_url': avatarUrl,
          })
          .eq('id', uid)
          .select()
          .single();
      await AnalyticsService.capture('onboarding_completed');
      return UserModel.fromJson(row);
    } on PostgrestException catch (e) {
      throw ProfileException(e.message);
    }
  }

  Future<List<ChallengeDefinitionModel>> fetchOnboardingChallenges(
    List<String> interests, {
    int limit = 3,
  }) async {
    final cleanInterests = _cleanInterests(interests);
    if (cleanInterests.isEmpty) return const [];
    try {
      final rows = await _db
          .from('challenge_definitions')
          .select(_challengeSelect)
          .eq('status', ChallengeDefinitionStatus.active.name)
          .inFilter('category', cleanInterests)
          .order('discovery_score', ascending: false)
          .limit(limit);
      return rows.map(ChallengeDefinitionModel.fromJson).toList();
    } on PostgrestException catch (e) {
      throw ProfileException(e.message);
    }
  }

  // ------------------------------------------------------------------
  // POSTS
  // ------------------------------------------------------------------

  Future<List<PostModel>> fetchUserPosts(
    String userId, {
    PostType type = PostType.post,
    int offset = 0,
    int limit = 30,
  }) async {
    // RLS in 0001 already filters out private posts for non-followers.
    final rows = await _db
        .from('posts')
        .select(_postSelect)
        .eq('user_id', userId)
        .eq('type', type.name)
        .order('is_pinned', ascending: false)
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);
    return rows.map((r) => PostModel.fromJson(_normalize(r))).toList();
  }

  // ------------------------------------------------------------------
  // FOLLOWS
  // ------------------------------------------------------------------

  Future<List<UserModel>> fetchFollowers(String userId) async {
    final rows = await _db
        .from('follows')
        .select('profiles:follower_id (*)')
        .eq('following_id', userId)
        .order('created_at', ascending: false);
    return _extractProfiles(rows);
  }

  Future<List<UserModel>> fetchFollowing(String userId) async {
    final rows = await _db
        .from('follows')
        .select('profiles:following_id (*)')
        .eq('follower_id', userId)
        .order('created_at', ascending: false);
    return _extractProfiles(rows);
  }

  Future<List<UserModel>> searchUsers(String query, {int limit = 20}) async {
    final trimmed = InputSanitizer.sanitizeText(query, maxLength: 60);
    if (trimmed.isEmpty) return const [];
    final safe = sanitizeSearchQuery(trimmed);
    if (safe.isEmpty) return const [];

    // search_users (0025) filters blocks in BOTH directions server-side —
    // profile RLS only hides users who blocked the viewer, not users the
    // viewer blocked, so search must exclude the latter explicitly.
    final rows = await _db.rpc(
      'search_users',
      params: {'p_query': safe, 'p_limit': limit},
    );
    return (rows as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(UserModel.fromJson)
        .toList();
  }

  Future<bool> isFollowing(String targetUserId) async {
    final uid = _uid;
    if (uid == null || uid == targetUserId) return false;
    final row = await _db
        .from('follows')
        .select('id')
        .eq('follower_id', uid)
        .eq('following_id', targetUserId)
        .maybeSingle();
    return row != null;
  }

  Future<bool> toggleFollow(String targetUserId) async {
    final uid = _uid;
    if (uid == null) throw ProfileException('Not signed in');
    if (uid == targetUserId) return false;

    if (!RateLimiter.check(RateLimiter.actionFollowUser)) {
      throw const RateLimitException();
    }

    final existing = await _db
        .from('follows')
        .select('id')
        .eq('follower_id', uid)
        .eq('following_id', targetUserId)
        .maybeSingle();

    if (existing != null) {
      await _db.from('follows').delete().eq('id', existing['id'] as String);
      return false;
    }

    await _db
        .from('follows')
        .insert({'follower_id': uid, 'following_id': targetUserId});

    try {
      await _db.rpc('insert_follow_notification', params: {
        'p_recipient_id': targetUserId,
      });
    } catch (_) {}
    return true;
  }

  Future<bool> unfollowUser(String targetUserId) async {
    final uid = _uid;
    if (uid == null) throw ProfileException('Not signed in');
    if (uid == targetUserId) return false;

    final existing = await _db
        .from('follows')
        .select('id')
        .eq('follower_id', uid)
        .eq('following_id', targetUserId)
        .maybeSingle();

    if (existing == null) return false;

    await _db.from('follows').delete().eq('id', existing['id'] as String);
    return true;
  }

  Future<void> blockUser(String targetUserId) async {
    final uid = _uid;
    if (uid == null) throw ProfileException('Not signed in');
    if (uid == targetUserId) {
      throw ProfileException('You cannot block yourself');
    }

    try {
      await _db
          .from('blocks')
          .insert({'blocker_id': uid, 'blocked_id': targetUserId});
    } on PostgrestException catch (e) {
      if (e.code == '23505') return;
      throw ProfileException(e.message);
    }
  }

  Future<List<UserModel>> fetchBlockedUsers() async {
    final uid = _uid;
    if (uid == null) return const [];
    final rows = await _db
        .from('blocks')
        .select('created_at, profiles:blocked_id (*)')
        .eq('blocker_id', uid)
        .order('created_at', ascending: false);
    return _extractProfiles(rows);
  }

  Future<void> unblockUser(String targetUserId) async {
    final uid = _uid;
    if (uid == null) throw ProfileException('Not signed in');
    await _db
        .from('blocks')
        .delete()
        .eq('blocker_id', uid)
        .eq('blocked_id', targetUserId);
  }

  Future<List<UserModel>> fetchSuggestedUsers({int limit = 10}) async {
    final uid = _uid;
    if (uid == null) return const [];
    final rows = await _db.rpc(
      'get_suggested_users',
      params: {'p_limit': limit},
    );
    return (rows as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(UserModel.fromJson)
        .toList();
  }

  // ------------------------------------------------------------------
  // NOTIFICATIONS
  // ------------------------------------------------------------------

  Future<List<NotificationModel>> fetchNotifications({int limit = 50}) async {
    final uid = _uid;
    if (uid == null) return const [];
    final rows = await _db
        .from('notifications')
        .select('*, profiles:sender_id (*)')
        .eq('recipient_id', uid)
        .order('created_at', ascending: false)
        .limit(limit);
    return rows.map((r) => NotificationModel.fromJson(_normalize(r))).toList();
  }

  Future<Map<String, PostModel>> fetchPostsByIds(Iterable<String> ids) async {
    if (ids.isEmpty) return const {};
    final rows = await _db
        .from('posts')
        .select(_postSelect)
        .inFilter('id', ids.toList());
    final out = <String, PostModel>{};
    for (final r in rows) {
      final post = PostModel.fromJson(_normalize(r));
      out[post.id] = post;
    }
    return out;
  }

  Future<void> markAllNotificationsRead() async {
    final uid = _uid;
    if (uid == null) return;
    await _db
        .from('notifications')
        .update({'is_read': true})
        .eq('recipient_id', uid)
        .eq('is_read', false);
  }

  Future<void> markNotificationRead(String id) async {
    await _db.from('notifications').update({'is_read': true}).eq('id', id);
  }

  Future<int> fetchUnreadNotificationCount() async {
    final uid = _uid;
    if (uid == null) return 0;
    final res = await _db
        .from('notifications')
        .select('id')
        .eq('recipient_id', uid)
        .eq('is_read', false)
        .count(CountOption.exact);
    return res.count;
  }

  // ------------------------------------------------------------------
  // PASSWORD / ACCOUNT
  // ------------------------------------------------------------------

  Future<void> updatePassword(String newPassword) async {
    try {
      await _db.auth.updateUser(UserAttributes(password: newPassword));
    } on AuthException catch (e) {
      throw ProfileException(e.message);
    }
  }

  Future<void> changeEmail({
    required String newEmail,
    required String password,
  }) async {
    final currentEmail = _db.auth.currentUser?.email;
    final cleanEmail = newEmail.trim().toLowerCase();
    if (currentEmail == null || currentEmail.isEmpty) {
      throw ProfileException('Current email is unavailable');
    }
    if (!InputSanitizer.validateEmail(cleanEmail)) {
      throw ProfileException('Enter a valid email address');
    }
    if (cleanEmail == currentEmail.toLowerCase()) {
      throw ProfileException('Enter a different email address');
    }
    if (password.isEmpty) {
      throw ProfileException('Enter your password to confirm');
    }

    try {
      await _db.auth.signInWithPassword(
        email: currentEmail,
        password: password,
      );
      await _db.auth.updateUser(UserAttributes(email: cleanEmail));
    } on AuthException catch (e) {
      throw ProfileException(_friendlyAuthError(e.message));
    } catch (_) {
      throw ProfileException('Could not update email. Please try again.');
    }
  }

  Future<void> deleteAccount() async {
    try {
      await _db.rpc('schedule_account_deletion');
    } on PostgrestException catch (e) {
      throw ProfileException(e.message);
    }
    await _db.auth.signOut();
  }

  Future<DateTime> scheduleAccountDeletion() async {
    try {
      final result = await _db.rpc('schedule_account_deletion');
      return DateTime.parse(result as String);
    } on PostgrestException catch (e) {
      throw ProfileException(e.message);
    }
  }

  Future<void> cancelScheduledAccountDeletion() async {
    try {
      await _db.rpc('cancel_account_deletion');
    } on PostgrestException catch (e) {
      throw ProfileException(e.message);
    }
  }

  // ------------------------------------------------------------------
  // helpers
  // ------------------------------------------------------------------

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

  List<UserModel> _extractProfiles(List<dynamic> rows) {
    final out = <UserModel>[];
    for (final r in rows) {
      if (r is Map<String, dynamic>) {
        final p = r['profiles'];
        if (p is Map<String, dynamic>) {
          out.add(UserModel.fromJson(p));
        }
      }
    }
    return out;
  }

  static const defaultNotificationPreferences = {
    'push_notifications': true,
    'likes': true,
    'comments': true,
    'follows': true,
    'challenge_calls': true,
    'challenge_updates': true,
    'messages': true,
    'challenge_winner': true,
  };

  Map<String, bool> _preferencesFromJson(dynamic raw) {
    final out = Map<String, bool>.from(defaultNotificationPreferences);
    if (raw is Map) {
      for (final entry in raw.entries) {
        if (entry.key is String && entry.value is bool) {
          out[entry.key as String] = entry.value as bool;
        }
      }
    }
    return out;
  }

  String _normalizeWebsiteUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final withScheme = trimmed.contains('://') ? trimmed : 'https://$trimmed';
    final uri = Uri.tryParse(withScheme);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw ProfileException('Enter a valid website URL');
    }
    return uri.toString();
  }

  Future<void> _ensureProfileRow(String displayName) async {
    final uid = _uid;
    final user = _db.auth.currentUser;
    if (uid == null || user == null) throw ProfileException('Not signed in');
    final existing =
        await _db.from('profiles').select('id').eq('id', uid).maybeSingle();
    if (existing != null) return;

    final metadata = user.userMetadata ?? const <String, dynamic>{};
    final rawUsername = metadata['username'] as String? ??
        user.email?.split('@').first ??
        displayName;
    var username = InputSanitizer.sanitizeUsername(rawUsername);
    if (username.isEmpty) username = 'user_${uid.substring(0, 8)}';

    var candidate = username;
    final suffix = uid.replaceAll('-', '').substring(0, 6);
    final taken = await _db
        .from('profiles')
        .select('id')
        .eq('username', candidate)
        .maybeSingle();
    if (taken != null) {
      candidate = InputSanitizer.sanitizeUsername('${username}_$suffix');
      if (candidate.isEmpty) candidate = 'user_$suffix';
    }

    await _db.from('profiles').insert({
      'id': uid,
      'username': candidate,
      'display_name': displayName.isEmpty ? candidate : displayName,
    });
  }

  List<String> _cleanInterests(List<String> interests) {
    final out = <String>[];
    for (final interest in interests) {
      final clean = InputSanitizer.sanitizeText(interest, maxLength: 40);
      if (clean.isEmpty || out.contains(clean)) continue;
      out.add(clean);
      if (out.length == 5) break;
    }
    return out;
  }

  String _friendlyAuthError(String raw) {
    final msg = raw.toLowerCase();
    if (msg.contains('invalid login') || msg.contains('invalid credentials')) {
      return 'Wrong password.';
    }
    if (msg.contains('already') || msg.contains('registered')) {
      return 'That email is already taken.';
    }
    if (msg.contains('same')) return 'Enter a different email address.';
    return raw;
  }
}
