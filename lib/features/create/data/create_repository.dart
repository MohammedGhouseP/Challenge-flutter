import 'package:image_picker/image_picker.dart';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/analytics/analytics_service.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../core/utils/input_sanitizer.dart';
import '../../../core/utils/rate_limiter.dart';
import '../../../shared/models/challenge_model.dart';
import '../../../shared/models/post_model.dart';
import '../../../shared/utils/search_utils.dart';

class CreateException implements Exception {
  final String message;
  CreateException(this.message);
  @override
  String toString() => message;
}

class UploadedMedia {
  final String url;
  final String mediaType; // 'image' | 'video'
  const UploadedMedia({required this.url, required this.mediaType});
}

class CreateRepository {
  CreateRepository();

  static const _bucket = AppConstants.bucketPosts;
  static const _uuid = Uuid();

  SupabaseClient get _db => SupabaseService.client;
  String? get _uid => SupabaseService.currentUserId;

  // ------------------------------------------------------------------
  // Uploads
  // ------------------------------------------------------------------

  /// Upload a single picked file. Returns the public URL.
  Future<UploadedMedia> uploadOne(XFile file, String mediaType) async {
    final uid = _uid;
    if (uid == null) throw CreateException('Not signed in');

    final length = await file.length();
    if (!InputSanitizer.validateFileBytes(length, maxMB: 50)) {
      throw CreateException('File is larger than 50MB');
    }

    final sourceName = file.name.isNotEmpty ? file.name : file.path;
    final ext = p.extension(sourceName).toLowerCase().replaceFirst('.', '');
    final safeExt = ext.isEmpty ? (mediaType == 'video' ? 'mp4' : 'jpg') : ext;
    if (!InputSanitizer.allowedMediaExts.contains(safeExt)) {
      throw CreateException('Unsupported file type: .$safeExt');
    }

    final bytes = await file.readAsBytes();
    final header = bytes.length > 16 ? bytes.sublist(0, 16) : bytes;
    final sniffedMime = lookupMimeType(sourceName, headerBytes: header);
    if (sniffedMime != null &&
        !InputSanitizer.allowedMediaMimePrefixes
            .any((p) => sniffedMime.startsWith(p))) {
      throw CreateException('Unsupported file content type: $sniffedMime');
    }

    // Path is uid/<uuid>.<ext> — owner-folder satisfies storage RLS,
    // UUID prevents user-controlled filenames from reaching storage.
    final path = '$uid/${_uuid.v4()}.$safeExt';
    final contentType =
        sniffedMime ?? (mediaType == 'video' ? 'video/mp4' : 'image/jpeg');

    try {
      await _db.storage.from(_bucket).uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: contentType, upsert: false),
          );
    } on StorageException catch (e) {
      throw CreateException(e.message);
    } catch (e) {
      throw CreateException('Upload failed: $e');
    }

    final url = _db.storage.from(_bucket).getPublicUrl(path);
    return UploadedMedia(url: url, mediaType: mediaType);
  }

  // ------------------------------------------------------------------
  // Insert post
  // ------------------------------------------------------------------

  Future<PostModel> createPost({
    required PostType type,
    required List<String> mediaUrls,
    required List<String> mediaTypes,
    List<Map<String, dynamic>>? pollOptions,
    String? caption,
    String? challengeKeyword,
    String? challengeDefinitionId,
    String? quotedPostId,
    List<String> taggedUserIds = const [],
    required PostVisibility visibility,
    bool commentsDisabled = false,
    String? location,
  }) async {
    final uid = _uid;
    if (uid == null) throw CreateException('Not signed in');

    if (!RateLimiter.check(RateLimiter.actionCreatePost)) {
      throw const RateLimitException();
    }

    String? keyword;
    if (challengeKeyword != null && challengeKeyword.isNotEmpty) {
      keyword = InputSanitizer.sanitizeChallengeKeyword(challengeKeyword);
      if (keyword.isEmpty) {
        throw CreateException(
          'Challenge keyword must be 3–30 chars: letters, numbers, "_".',
        );
      }
    }
    if (type == PostType.challenge && (keyword == null || keyword.isEmpty)) {
      throw CreateException('Challenge keyword is required');
    }

    final cleanCaption =
        caption == null ? null : InputSanitizer.sanitizeCaption(caption);
    final cleanLocation = location == null
        ? null
        : InputSanitizer.sanitizeText(location, maxLength: 100);

    try {
      final row = await _db
          .from('posts')
          .insert({
            'user_id': uid,
            'type': type.name,
            'caption': cleanCaption,
            'challenge_keyword': keyword,
            'challenge_definition_id': challengeDefinitionId,
            'media_urls': mediaUrls,
            'media_types': mediaTypes,
            'poll_options': pollOptions,
            'quoted_post_id': quotedPostId,
            'visibility': visibility.name,
            'comments_disabled': commentsDisabled,
            'location': cleanLocation == null || cleanLocation.isEmpty
                ? null
                : cleanLocation,
          })
          .select('*, profiles:user_id (*)')
          .single();

      final postId = row['id'] as String;
      final uniqueTaggedIds = taggedUserIds
          .where((id) => id.isNotEmpty && id != uid)
          .toSet()
          .take(10)
          .toList();
      if (uniqueTaggedIds.isNotEmpty) {
        await _db.from('post_tags').insert(
              uniqueTaggedIds
                  .map((id) => {
                        'post_id': postId,
                        'tagged_user_id': id,
                      })
                  .toList(),
            );
        for (final taggedId in uniqueTaggedIds) {
          await _safeNotifyTaggedUser(
            recipientId: taggedId,
            postId: postId,
          );
        }
      }

      await AnalyticsService.capture(
        'post_created',
        properties: {
          'type': type == PostType.challenge ? 'challenge_post' : 'post',
        },
      );

      return PostModel.fromJson(_normalize(row));
    } on PostgrestException catch (e) {
      throw CreateException(e.message);
    } catch (e) {
      throw CreateException('Could not create post: $e');
    }
  }

  // ------------------------------------------------------------------
  // Keyword lookup
  // ------------------------------------------------------------------

  Future<ChallengeModel?> checkKeywordExists(String keyword) async {
    final raw = InputSanitizer.sanitizeChallengeKeyword(keyword);
    if (raw.isEmpty) return null;
    final safe = sanitizeSearchQuery(raw, maxLength: 30);
    final row = await _db
        .from('challenges')
        .select()
        .ilike('keyword', safe)
        .maybeSingle();
    if (row == null) return null;
    return ChallengeModel.fromJson(row);
  }

  // ------------------------------------------------------------------
  // Internals
  // ------------------------------------------------------------------

  Map<String, dynamic> _normalize(Map<String, dynamic> row) {
    final profile = row['profiles'];
    if (profile is List && profile.isNotEmpty) {
      row['profiles'] = profile.first;
    }
    return row;
  }

  Future<void> _safeNotifyTaggedUser({
    required String recipientId,
    required String postId,
  }) async {
    try {
      await _db.rpc('insert_post_tag_notification', params: {
        'p_recipient_id': recipientId,
        'p_post_id': postId,
      });
    } catch (_) {}
  }
}
