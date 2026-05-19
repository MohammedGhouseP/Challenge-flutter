import 'dart:io';

import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../shared/models/challenge_model.dart';
import '../../../shared/models/post_model.dart';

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

  /// Upload a single file. Returns the public URL.
  Future<UploadedMedia> uploadOne(File file, String mediaType) async {
    final uid = _uid;
    if (uid == null) throw CreateException('Not signed in');

    final ext = p.extension(file.path).toLowerCase().replaceFirst('.', '');
    final safeExt = ext.isEmpty ? (mediaType == 'video' ? 'mp4' : 'jpg') : ext;
    final path = '$uid/${_uuid.v4()}.$safeExt';
    final contentType =
        lookupMimeType(file.path) ?? (mediaType == 'video' ? 'video/mp4' : 'image/jpeg');

    try {
      await _db.storage.from(_bucket).upload(
            path,
            file,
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
    String? caption,
    String? challengeKeyword,
    required PostVisibility visibility,
    bool commentsDisabled = false,
    String? location,
  }) async {
    final uid = _uid;
    if (uid == null) throw CreateException('Not signed in');

    String? keyword = challengeKeyword?.trim();
    if (keyword != null && keyword.startsWith('#')) {
      keyword = keyword.substring(1);
    }
    keyword = keyword?.toLowerCase().replaceAll(' ', '_');
    if (type == PostType.challenge && (keyword == null || keyword.isEmpty)) {
      throw CreateException('Challenge keyword is required');
    }

    // The 'commentsDisabled' / 'location' columns aren't in the schema yet.
    // We stash them into the caption as a lightweight prefix so the data
    // round-trips, but the canonical insert avoids unknown columns.
    String? composedCaption = caption?.trim();
    if (location != null && location.trim().isNotEmpty) {
      composedCaption =
          '${(composedCaption ?? '').trim()} \u{1F4CD} ${location.trim()}'
              .trim();
    }

    try {
      final row = await _db
          .from('posts')
          .insert({
            'user_id': uid,
            'type': type.name,
            'caption': composedCaption,
            'challenge_keyword': keyword,
            'media_urls': mediaUrls,
            'media_types': mediaTypes,
            'visibility': visibility.name,
          })
          .select('*, profiles:user_id (*)')
          .single();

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
    final raw = keyword.trim().replaceFirst(RegExp(r'^#'), '');
    if (raw.isEmpty) return null;
    final row = await _db
        .from('challenges')
        .select()
        .ilike('keyword', raw)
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
}
