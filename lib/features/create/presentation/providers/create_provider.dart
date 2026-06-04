import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;
import 'package:video_player/video_player.dart';

import '../../../../shared/models/challenge_model.dart';
import '../../../../shared/models/post_model.dart';
import '../../data/create_repository.dart';

final createRepositoryProvider = Provider<CreateRepository>((ref) {
  return CreateRepository();
});

enum UploadStatus { idle, uploading, success, error }

class PickedMedia {
  final XFile? file;
  final String? remoteUrl;
  final MediaType mediaType;
  final Duration? videoDuration;

  const PickedMedia({
    this.file,
    this.remoteUrl,
    required this.mediaType,
    this.videoDuration,
  });

  bool get isRemote => remoteUrl != null;

  /// Path for local previews. Empty for remote.
  String get localPath => file?.path ?? '';

  /// Used by Image.file / VideoPlayerController.file.
  File? get asFile => file == null ? null : File(file!.path);
}

class CreateState {
  final PostType type;
  final List<PickedMedia> mediaList;
  final int primaryIndex;
  final String caption;
  final String challengeKeyword;
  final PostVisibility visibility;
  final bool commentsDisabled;
  final String? location;
  final bool moreOptionsExpanded;
  final UploadStatus status;
  final double uploadProgress;
  final int uploadingIndex; // 1-based for "Uploading X of N"
  final String? errorMessage;
  final String? validationError;

  const CreateState({
    this.type = PostType.post,
    this.mediaList = const [],
    this.primaryIndex = 0,
    this.caption = '',
    this.challengeKeyword = '',
    this.visibility = PostVisibility.public,
    this.commentsDisabled = false,
    this.location,
    this.moreOptionsExpanded = false,
    this.status = UploadStatus.idle,
    this.uploadProgress = 0.0,
    this.uploadingIndex = 0,
    this.errorMessage,
    this.validationError,
  });

  bool get isReadyToSubmit {
    if (mediaList.isEmpty) return false;
    if (type == PostType.challenge) {
      if (mediaList.length != 1) return false;
      final k = _stripHash(challengeKeyword);
      if (k.length < 3 || k.length > 30) return false;
      if (k.contains(' ')) return false;
    } else {
      if (mediaList.length > 10) return false;
    }
    return status != UploadStatus.uploading;
  }

  static String _stripHash(String s) =>
      s.trim().replaceFirst(RegExp(r'^#'), '');

  CreateState copyWith({
    PostType? type,
    List<PickedMedia>? mediaList,
    int? primaryIndex,
    String? caption,
    String? challengeKeyword,
    PostVisibility? visibility,
    bool? commentsDisabled,
    String? location,
    bool clearLocation = false,
    bool? moreOptionsExpanded,
    UploadStatus? status,
    double? uploadProgress,
    int? uploadingIndex,
    String? errorMessage,
    bool clearError = false,
    String? validationError,
    bool clearValidation = false,
  }) =>
      CreateState(
        type: type ?? this.type,
        mediaList: mediaList ?? this.mediaList,
        primaryIndex: primaryIndex ?? this.primaryIndex,
        caption: caption ?? this.caption,
        challengeKeyword: challengeKeyword ?? this.challengeKeyword,
        visibility: visibility ?? this.visibility,
        commentsDisabled: commentsDisabled ?? this.commentsDisabled,
        location: clearLocation ? null : (location ?? this.location),
        moreOptionsExpanded: moreOptionsExpanded ?? this.moreOptionsExpanded,
        status: status ?? this.status,
        uploadProgress: uploadProgress ?? this.uploadProgress,
        uploadingIndex: uploadingIndex ?? this.uploadingIndex,
        errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
        validationError:
            clearValidation ? null : (validationError ?? this.validationError),
      );
}

class CreateController extends StateNotifier<CreateState> {
  CreateController(this._repo) : super(const CreateState());

  final CreateRepository _repo;
  final _picker = ImagePicker();
  bool _cancelRequested = false;

  static const _maxBytes = 50 * 1024 * 1024; // 50 MB
  static const _maxPostMedia = 10;
  static const _imageExts = {
    'jpg',
    'jpeg',
    'png',
    'gif',
    'webp',
    'heic',
    'heif',
    'bmp',
  };
  static const _videoExts = {
    'mp4',
    'mov',
    'm4v',
    'webm',
    '3gp',
    'avi',
    'mkv',
  };

  // ---- initialisation -----------------------------------------------

  void initWith({
    PostType? type,
    String? prefilledKeyword,
    List<String>? prefilledMediaUrls,
  }) {
    final media = <PickedMedia>[];
    if (prefilledMediaUrls != null) {
      for (final url in prefilledMediaUrls) {
        media.add(PickedMedia(
          remoteUrl: url,
          mediaType: _mediaTypeForRemoteUrl(url),
        ));
      }
    }
    state = CreateState(
      type: type ?? PostType.post,
      mediaList: media,
      challengeKeyword: prefilledKeyword ?? '',
    );
  }

  // ---- type ---------------------------------------------------------

  void setType(PostType type) {
    var list = state.mediaList;
    if (type == PostType.challenge && list.length > 1) {
      list = [list.first];
    }
    state = state.copyWith(type: type, mediaList: list, primaryIndex: 0);
  }

  // ---- media --------------------------------------------------------

  Future<void> pickFromCamera({bool video = false}) async {
    final XFile? picked = video
        ? await _picker.pickVideo(source: ImageSource.camera)
        : await _picker.pickImage(source: ImageSource.camera);
    if (picked == null) return;
    await _addPickedFiles([picked], inferVideo: video);
  }

  Future<void> pickFromGallery() async {
    if (state.type == PostType.challenge) {
      final picked = await _picker.pickMedia();
      if (picked == null) return;
      await _addPickedFiles([picked], inferVideo: false);
    } else {
      final picked = await _picker.pickMultipleMedia();
      if (picked.isEmpty) return;
      await _addPickedFiles(picked, inferVideo: false);
    }
  }

  Future<void> pickVideo() async {
    final picked = await _picker.pickVideo(source: ImageSource.gallery);
    if (picked == null) return;
    await _addPickedFiles([picked], inferVideo: true);
  }

  Future<void> _addPickedFiles(List<XFile> files,
      {required bool inferVideo}) async {
    final newItems = <PickedMedia>[];
    final rejected = <String>[];

    for (final f in files) {
      final file = File(f.path);

      // Edge: file vanished between pick and now (rare, but happens on
      // Android when picking from cloud sources).
      if (!await file.exists()) {
        rejected.add('${p.basename(f.path)} (not found)');
        continue;
      }

      final size = await file.length();
      if (size <= 0) {
        rejected.add('${p.basename(f.path)} (empty)');
        continue;
      }
      if (size > _maxBytes) {
        rejected.add('${p.basename(f.path)} (>50MB)');
        continue;
      }

      final classified = await _classify(f, inferVideo: inferVideo);
      if (classified == null) {
        final ext = p.extension(f.path).toLowerCase().replaceFirst('.', '');
        rejected.add(
            ext.isEmpty ? p.basename(f.path) : '${p.basename(f.path)} (.$ext)');
        continue;
      }

      Duration? duration;
      if (classified == MediaType.video) {
        duration = await _safeVideoDuration(file);
      }

      newItems.add(PickedMedia(
        file: f,
        mediaType: classified,
        videoDuration: duration,
      ));
    }

    if (rejected.isNotEmpty) {
      final msg = rejected.length == 1
          ? 'Skipped: ${rejected.first}'
          : 'Skipped ${rejected.length} files: ${rejected.take(2).join(', ')}'
              '${rejected.length > 2 ? '…' : ''}';
      state = state.copyWith(validationError: msg);
    }

    if (newItems.isEmpty) return;

    if (state.type == PostType.challenge) {
      state = state.copyWith(
        mediaList: [newItems.first],
        primaryIndex: 0,
        clearValidation: rejected.isEmpty,
      );
      return;
    }

    final combined = [...state.mediaList, ...newItems];
    if (combined.length > _maxPostMedia) {
      state = state.copyWith(
        mediaList: combined.sublist(0, _maxPostMedia),
        validationError: 'Up to $_maxPostMedia media items per post.',
      );
    } else {
      state = state.copyWith(
        mediaList: combined,
        clearValidation: rejected.isEmpty,
      );
    }
  }

  /// Detect whether a picked file is an image or video, falling back through
  /// extension → image_picker MIME → file-header magic bytes so cloud picks
  /// (Google Photos, Drive, etc.) and HEIC files don't get incorrectly
  /// rejected. Returns null when the file is genuinely unsupported.
  Future<MediaType?> _classify(XFile f, {required bool inferVideo}) async {
    if (inferVideo) return MediaType.video;

    // 1. Path extension
    final ext = p.extension(f.path).toLowerCase().replaceFirst('.', '');
    if (ext.isNotEmpty) {
      if (_videoExts.contains(ext)) return MediaType.video;
      if (_imageExts.contains(ext)) return MediaType.image;
    }

    // 2. MIME type as reported by the picker (Android often fills this in
    // for content:// URIs that have no extension).
    final pickerMime = f.mimeType;
    if (pickerMime != null) {
      if (pickerMime.startsWith('video/')) return MediaType.video;
      if (pickerMime.startsWith('image/')) return MediaType.image;
    }

    // 3. Sniff the first 16 bytes and ask the mime package — recognises
    // JPEG/PNG/GIF/WebP/HEIC/MP4/MOV/WebM signatures.
    try {
      final header = await File(f.path).openRead(0, 16).first.timeout(
            const Duration(seconds: 2),
          );
      final sniffed = lookupMimeType(f.path, headerBytes: header);
      if (sniffed != null) {
        if (sniffed.startsWith('video/')) return MediaType.video;
        if (sniffed.startsWith('image/')) return MediaType.image;
      }
    } catch (_) {
      // ignore — fall through to null
    }

    return null;
  }

  Future<Duration?> _safeVideoDuration(File file) async {
    try {
      final c = VideoPlayerController.file(file);
      await c.initialize();
      final d = c.value.duration;
      await c.dispose();
      return d;
    } catch (_) {
      return null;
    }
  }

  static MediaType _mediaTypeForRemoteUrl(String url) {
    final parsed = Uri.tryParse(url);
    final path =
        (parsed?.path.isNotEmpty == true ? parsed!.path : url).toLowerCase();
    final ext = p.extension(path).replaceFirst('.', '');
    return _videoExts.contains(ext) ? MediaType.video : MediaType.image;
  }

  void removeMedia(int index) {
    if (index < 0 || index >= state.mediaList.length) return;
    final list = [...state.mediaList]..removeAt(index);
    final primary = list.isEmpty
        ? 0
        : state.primaryIndex >= list.length
            ? list.length - 1
            : state.primaryIndex;
    state = state.copyWith(mediaList: list, primaryIndex: primary);
  }

  void reorderMedia(int oldIndex, int newIndex) {
    if (oldIndex == newIndex) return;
    final list = [...state.mediaList];
    if (newIndex > oldIndex) newIndex -= 1;
    final item = list.removeAt(oldIndex);
    list.insert(newIndex, item);
    state = state.copyWith(mediaList: list, primaryIndex: 0);
  }

  void setPrimaryIndex(int index) {
    if (index < 0 || index >= state.mediaList.length) return;
    state = state.copyWith(primaryIndex: index);
  }

  // ---- text inputs --------------------------------------------------

  void setCaption(String value) =>
      state = state.copyWith(caption: value, clearValidation: true);

  void setKeyword(String value) {
    final cleaned = value
        .replaceFirst(RegExp(r'^#'), '')
        .toLowerCase()
        .replaceAll(' ', '_');
    state = state.copyWith(challengeKeyword: cleaned, clearValidation: true);
  }

  void setVisibility(PostVisibility v) => state = state.copyWith(visibility: v);

  void toggleCommentsDisabled() =>
      state = state.copyWith(commentsDisabled: !state.commentsDisabled);

  void setLocation(String? location) {
    if (location == null || location.trim().isEmpty) {
      state = state.copyWith(clearLocation: true);
    } else {
      state = state.copyWith(location: location.trim());
    }
  }

  void setMoreOptionsExpanded(bool expanded) =>
      state = state.copyWith(moreOptionsExpanded: expanded);

  // ---- submit -------------------------------------------------------

  void cancelUpload() {
    if (state.status != UploadStatus.uploading) return;
    _cancelRequested = true;
  }

  Future<PostModel?> submit() async {
    if (!state.isReadyToSubmit) return null;

    _cancelRequested = false;
    state = state.copyWith(
      status: UploadStatus.uploading,
      uploadProgress: 0,
      uploadingIndex: 0,
      clearError: true,
    );

    try {
      final uploaded = <String>[];
      final types = <String>[];
      final total = state.mediaList.length;

      for (var i = 0; i < total; i++) {
        if (_cancelRequested) {
          throw CreateException('Upload canceled');
        }
        final m = state.mediaList[i];
        state = state.copyWith(
          uploadingIndex: i + 1,
          uploadProgress: i / total,
        );

        if (m.isRemote) {
          // Re-use existing storage URL (Send as Challenge).
          uploaded.add(m.remoteUrl!);
          types.add(m.mediaType.name);
        } else {
          final result = await _repo.uploadOne(m.asFile!, m.mediaType.name);
          uploaded.add(result.url);
          types.add(result.mediaType);
        }

        state = state.copyWith(uploadProgress: (i + 1) / total);
      }

      final created = await _repo.createPost(
        type: state.type,
        mediaUrls: uploaded,
        mediaTypes: types,
        caption: state.caption.isEmpty ? null : state.caption,
        challengeKeyword:
            state.type == PostType.challenge ? state.challengeKeyword : null,
        visibility: state.visibility,
        commentsDisabled: state.commentsDisabled,
        location: state.location,
      );

      state = state.copyWith(
        status: UploadStatus.success,
        uploadProgress: 1.0,
      );
      return created;
    } on CreateException catch (e) {
      state =
          state.copyWith(status: UploadStatus.error, errorMessage: e.message);
      return null;
    } catch (e) {
      state = state.copyWith(
          status: UploadStatus.error, errorMessage: 'Upload failed: $e');
      return null;
    } finally {
      _cancelRequested = false;
    }
  }

  void resetStatus() {
    state = state.copyWith(
      status: UploadStatus.idle,
      uploadProgress: 0,
      uploadingIndex: 0,
      clearError: true,
    );
  }

  void reset() {
    state = const CreateState();
  }
}

final createControllerProvider =
    StateNotifierProvider.autoDispose<CreateController, CreateState>((ref) {
  return CreateController(ref.watch(createRepositoryProvider));
});

// --------------------------------------------------------------------
// Keyword hint (debounced)
// --------------------------------------------------------------------

final _keywordDebouncedProvider =
    FutureProvider.autoDispose<String>((ref) async {
  final raw = ref.watch(createControllerProvider).challengeKeyword;
  final completer = Completer<String>();
  final timer = Timer(const Duration(milliseconds: 500), () {
    if (!completer.isCompleted) completer.complete(raw);
  });
  ref.onDispose(() {
    timer.cancel();
    if (!completer.isCompleted) completer.complete(raw);
  });
  return completer.future;
});

class KeywordHint {
  final String keyword;
  final ChallengeModel? challenge;
  const KeywordHint({required this.keyword, this.challenge});

  bool get isEmpty => keyword.length < 3;
  bool get isExisting => challenge != null;
  bool get isNew => keyword.length >= 3 && challenge == null;
}

final keywordHintProvider =
    FutureProvider.autoDispose<KeywordHint>((ref) async {
  final keyword = await ref.watch(_keywordDebouncedProvider.future);
  if (keyword.length < 3) return KeywordHint(keyword: keyword);
  final challenge =
      await ref.watch(createRepositoryProvider).checkKeywordExists(keyword);
  return KeywordHint(keyword: keyword, challenge: challenge);
});
