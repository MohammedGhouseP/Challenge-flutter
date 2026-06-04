import 'dart:io';

import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../core/utils/input_sanitizer.dart';
import '../../../core/utils/rate_limiter.dart';
import '../../../shared/models/notification_model.dart';
import '../../../shared/models/post_model.dart';
import '../../../shared/models/user_model.dart';
import '../../../shared/utils/search_utils.dart';

class ProfileException implements Exception {
  final String message;
  ProfileException(this.message);
  @override
  String toString() => message;
}

class ProfileRepository {
  ProfileRepository();

  static const _avatarBucket = AppConstants.bucketAvatars;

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
    String? username,
    File? avatarFile,
    bool? isPrivate,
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

  Future<String> _uploadAvatar(String uid, File file) async {
    if (!InputSanitizer.validateFileSize(file, maxMB: 10)) {
      throw ProfileException('Avatar must be smaller than 10MB');
    }
    final ext = p.extension(file.path).toLowerCase().replaceFirst('.', '');
    final safeExt = ext.isEmpty ? 'jpg' : ext;
    const allowed = ['jpg', 'jpeg', 'png', 'gif', 'webp', 'heic', 'heif'];
    if (!allowed.contains(safeExt)) {
      throw ProfileException('Avatar must be an image');
    }
    final sniffed = lookupMimeType(file.path);
    if (sniffed != null && !sniffed.startsWith('image/')) {
      throw ProfileException('Avatar must be an image');
    }
    final path = '$uid/avatar.$safeExt';
    final contentType = sniffed ?? 'image/jpeg';

    try {
      await _db.storage.from(_avatarBucket).upload(
            path,
            file,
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
        .select('*, profiles:user_id (*)')
        .eq('user_id', userId)
        .eq('type', type.name)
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
      await _db.from('notifications').insert({
        'recipient_id': targetUserId,
        'sender_id': uid,
        'type': 'follow',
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
        .select('*, profiles:user_id (*)')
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

  Future<void> deleteAccount() async {
    try {
      await _db.rpc('fn_delete_my_account');
    } on PostgrestException catch (e) {
      throw ProfileException(e.message);
    }
    await _db.auth.signOut();
  }

  // ------------------------------------------------------------------
  // helpers
  // ------------------------------------------------------------------

  Map<String, dynamic> _normalize(Map<String, dynamic> row) {
    final profile = row['profiles'];
    if (profile is List && profile.isNotEmpty) {
      row['profiles'] = profile.first;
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
}
