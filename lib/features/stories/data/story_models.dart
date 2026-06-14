import '../../../shared/models/user_model.dart';

enum StoryMediaType { image, video }

class StoryModel {
  final String id;
  final String userId;
  final String mediaUrl;
  final StoryMediaType mediaType;
  final String? caption;
  final int viewsCount;
  final DateTime expiresAt;
  final DateTime createdAt;
  final UserModel? author;
  final bool viewedByMe;

  const StoryModel({
    required this.id,
    required this.userId,
    required this.mediaUrl,
    required this.mediaType,
    this.caption,
    this.viewsCount = 0,
    required this.expiresAt,
    required this.createdAt,
    this.author,
    this.viewedByMe = false,
  });

  factory StoryModel.fromJson(
    Map<String, dynamic> json, {
    bool viewedByMe = false,
  }) =>
      StoryModel(
        id: json['id'] as String,
        userId: json['user_id'] as String,
        mediaUrl: json['media_url'] as String,
        mediaType: _mediaTypeFromString(json['media_type'] as String),
        caption: json['caption'] as String?,
        viewsCount: (json['views_count'] as int?) ?? 0,
        expiresAt: DateTime.parse(json['expires_at'] as String),
        createdAt: DateTime.parse(json['created_at'] as String),
        author: json['profiles'] is Map<String, dynamic>
            ? UserModel.fromJson(json['profiles'] as Map<String, dynamic>)
            : null,
        viewedByMe: viewedByMe,
      );

  StoryModel copyWith({
    int? viewsCount,
    bool? viewedByMe,
  }) =>
      StoryModel(
        id: id,
        userId: userId,
        mediaUrl: mediaUrl,
        mediaType: mediaType,
        caption: caption,
        viewsCount: viewsCount ?? this.viewsCount,
        expiresAt: expiresAt,
        createdAt: createdAt,
        author: author,
        viewedByMe: viewedByMe ?? this.viewedByMe,
      );

  static StoryMediaType _mediaTypeFromString(String value) =>
      StoryMediaType.values.firstWhere(
        (type) => type.name == value,
        orElse: () => StoryMediaType.image,
      );
}

class StoryGroup {
  final String userId;
  final UserModel? user;
  final List<StoryModel> stories;
  final bool isMine;

  const StoryGroup({
    required this.userId,
    required this.user,
    required this.stories,
    required this.isMine,
  });

  bool get hasUnwatched => !isMine && stories.any((story) => !story.viewedByMe);
}

class StoryViewerModel {
  final UserModel user;
  final DateTime viewedAt;

  const StoryViewerModel({
    required this.user,
    required this.viewedAt,
  });
}

class StoryViewerArgs {
  final List<StoryGroup> groups;
  final int initialGroupIndex;

  const StoryViewerArgs({
    required this.groups,
    required this.initialGroupIndex,
  });
}
