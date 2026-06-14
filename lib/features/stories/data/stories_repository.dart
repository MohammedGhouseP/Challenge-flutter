import 'dart:async';

import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../core/utils/input_sanitizer.dart';
import '../../../shared/models/user_model.dart';
import '../../create/data/create_repository.dart';
import 'story_models.dart';

class StoriesException implements Exception {
  final String message;
  const StoriesException(this.message);

  @override
  String toString() => message;
}

class StoriesRepository {
  StoriesRepository({CreateRepository? uploadRepository})
      : _uploadRepository = uploadRepository ?? CreateRepository();

  final CreateRepository _uploadRepository;

  SupabaseClient get _db => SupabaseService.client;
  String? get _uid => SupabaseService.currentUserId;

  Stream<List<StoryGroup>> watchStoryGroups() {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);

    final controller = StreamController<List<StoryGroup>>();
    RealtimeChannel? channel;
    Timer? expiryTimer;
    bool isEmitting = false;
    bool emitQueued = false;
    late Future<void> Function() emit;

    void scheduleNextExpiry(List<StoryGroup> groups) {
      expiryTimer?.cancel();
      final now = DateTime.now().toUtc();
      DateTime? nextExpiry;

      for (final group in groups) {
        for (final story in group.stories) {
          if (!story.expiresAt.isAfter(now)) continue;
          final currentNext = nextExpiry;
          if (currentNext == null || story.expiresAt.isBefore(currentNext)) {
            nextExpiry = story.expiresAt;
          }
        }
      }

      final expiry = nextExpiry;
      if (expiry == null) return;
      final delay = expiry.difference(now) + const Duration(seconds: 1);
      expiryTimer = Timer(delay.isNegative ? Duration.zero : delay, () {
        unawaited(emit());
      });
    }

    emit = () async {
      if (isEmitting) {
        emitQueued = true;
        return;
      }

      isEmitting = true;
      do {
        emitQueued = false;
        try {
          final groups = await fetchActiveStoryGroups();
          if (!controller.isClosed) {
            controller.add(groups);
            scheduleNextExpiry(groups);
          }
        } catch (e) {
          if (!controller.isClosed) controller.addError(e);
        }
      } while (emitQueued && !controller.isClosed);
      isEmitting = false;
    };

    channel = _db
        .channel('stories:$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'stories',
          callback: (_) => emit(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'story_views',
          callback: (_) => emit(),
        )..subscribe();

    scheduleMicrotask(emit);

    controller.onCancel = () async {
      expiryTimer?.cancel();
      final ch = channel;
      if (ch != null) await _db.removeChannel(ch);
    };

    return controller.stream;
  }

  Future<List<StoryGroup>> fetchActiveStoryGroups() async {
    final uid = _uid;
    if (uid == null) return const [];

    final rows = await _db
        .from('stories')
        .select('*, profiles:user_id (*)')
        .gt('expires_at', DateTime.now().toUtc().toIso8601String())
        .order('created_at', ascending: true);

    final rawStories =
        rows.cast<Map<String, dynamic>>().map(_normalize).toList();
    if (rawStories.isEmpty) return const [];

    final ids = rawStories.map((row) => row['id']).whereType<String>().toList();
    final viewedRows = await _db
        .from('story_views')
        .select('story_id')
        .eq('viewer_id', uid)
        .inFilter('story_id', ids);
    final viewedIds =
        viewedRows.map((row) => row['story_id']).whereType<String>().toSet();

    final grouped = <String, List<StoryModel>>{};
    final users = <String, UserModel?>{};
    for (final row in rawStories) {
      final userId = row['user_id'] as String;
      final story = StoryModel.fromJson(
        row,
        viewedByMe: userId == uid || viewedIds.contains(row['id']),
      );
      grouped.putIfAbsent(userId, () => []).add(story);
      users[userId] ??= story.author;
    }

    final groups = grouped.entries
        .map(
          (entry) => StoryGroup(
            userId: entry.key,
            user: users[entry.key],
            stories: entry.value,
            isMine: entry.key == uid,
          ),
        )
        .toList();

    groups.sort((a, b) {
      if (a.isMine) return -1;
      if (b.isMine) return 1;
      final aLatest = a.stories.last.createdAt;
      final bLatest = b.stories.last.createdAt;
      return bLatest.compareTo(aLatest);
    });
    return groups;
  }

  Future<StoryModel> createStory({
    required XFile mediaFile,
    required StoryMediaType mediaType,
    String? caption,
  }) async {
    final uid = _uid;
    if (uid == null) throw const StoriesException('Not signed in');

    final uploaded =
        await _uploadRepository.uploadOne(mediaFile, mediaType.name);
    final cleanCaption =
        caption == null ? null : InputSanitizer.sanitizeCaption(caption);

    try {
      final row = await _db
          .from('stories')
          .insert({
            'user_id': uid,
            'media_url': uploaded.url,
            'media_type': uploaded.mediaType,
            'caption': cleanCaption == null || cleanCaption.isEmpty
                ? null
                : cleanCaption,
          })
          .select('*, profiles:user_id (*)')
          .single();
      return StoryModel.fromJson(_normalize(row), viewedByMe: true);
    } on PostgrestException catch (e) {
      throw StoriesException(e.message);
    }
  }

  Future<void> markViewed(StoryModel story) async {
    final uid = _uid;
    if (uid == null || story.userId == uid) return;
    try {
      await _db.from('story_views').upsert(
        {
          'story_id': story.id,
          'viewer_id': uid,
          'viewed_at': DateTime.now().toUtc().toIso8601String(),
        },
        onConflict: 'story_id,viewer_id',
      );
    } catch (_) {
      // View tracking is best-effort and should never block navigation.
    }
  }

  Future<void> deleteStory(String storyId) async {
    final uid = _uid;
    if (uid == null) throw const StoriesException('Not signed in');
    final row = await _db
        .from('stories')
        .select('media_url')
        .eq('id', storyId)
        .eq('user_id', uid)
        .maybeSingle();
    await _db.from('stories').delete().eq('id', storyId).eq('user_id', uid);
    final mediaPath = _storagePathFromPublicUrl(row?['media_url'] as String?);
    if (mediaPath != null) {
      try {
        await _db.storage.from(AppConstants.bucketPosts).remove([mediaPath]);
      } catch (_) {
        // Storage cleanup is best-effort; the story row is already gone.
      }
    }
  }

  Future<List<StoryViewerModel>> fetchViewers(String storyId) async {
    final rows = await _db
        .from('story_views')
        .select('viewed_at, profiles:viewer_id (*)')
        .eq('story_id', storyId)
        .order('viewed_at', ascending: false);

    final viewers = <StoryViewerModel>[];
    for (final row in rows) {
      final profile = row['profiles'];
      if (profile is! Map<String, dynamic>) continue;
      viewers.add(
        StoryViewerModel(
          user: UserModel.fromJson(profile),
          viewedAt: DateTime.parse(row['viewed_at'] as String),
        ),
      );
    }
    return viewers;
  }

  Map<String, dynamic> _normalize(Map<String, dynamic> row) {
    final profile = row['profiles'];
    if (profile is List && profile.isNotEmpty) {
      row['profiles'] = profile.first;
    }
    return row;
  }

  String? _storagePathFromPublicUrl(String? url) {
    if (url == null || url.isEmpty) return null;
    final uri = Uri.tryParse(url);
    if (uri == null) return null;

    final marker = [
      'storage',
      'v1',
      'object',
      'public',
      AppConstants.bucketPosts,
    ];
    final segments = uri.pathSegments;
    for (var i = 0; i <= segments.length - marker.length; i++) {
      if (_sameSegments(segments, marker, i)) {
        final pathSegments = segments.skip(i + marker.length).toList();
        return pathSegments.isEmpty ? null : pathSegments.join('/');
      }
    }
    return null;
  }

  bool _sameSegments(List<String> source, List<String> marker, int offset) {
    for (var i = 0; i < marker.length; i++) {
      if (source[offset + i] != marker[i]) return false;
    }
    return true;
  }
}
