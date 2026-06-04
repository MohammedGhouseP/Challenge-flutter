import 'user_model.dart';

enum PostType { post, challenge }

enum MediaType { image, video }

enum PostVisibility { public, private }

class PostModel {
  final String id;
  final String userId;
  final PostType type;
  final String? caption;
  final String? challengeKeyword;
  final String? challengeDefinitionId;
  final List<String> mediaUrls;
  final List<MediaType> mediaTypes;
  final PostVisibility visibility;
  final int likesCount;
  final int commentsCount;
  final int sharesCount;
  final bool commentsDisabled;
  final String? location;
  final DateTime createdAt;

  /// Optional, populated when the post is fetched joined with its author.
  final UserModel? author;

  const PostModel({
    required this.id,
    required this.userId,
    required this.type,
    this.caption,
    this.challengeKeyword,
    this.challengeDefinitionId,
    this.mediaUrls = const [],
    this.mediaTypes = const [],
    this.visibility = PostVisibility.public,
    this.likesCount = 0,
    this.commentsCount = 0,
    this.sharesCount = 0,
    this.commentsDisabled = false,
    this.location,
    required this.createdAt,
    this.author,
  });

  factory PostModel.fromJson(Map<String, dynamic> json) {
    final rawUrls = json['media_urls'] as List<dynamic>?;
    final rawTypes = json['media_types'] as List<dynamic>?;

    return PostModel(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      type: _postTypeFromString(json['type'] as String),
      caption: json['caption'] as String?,
      challengeKeyword: json['challenge_keyword'] as String?,
      challengeDefinitionId: json['challenge_definition_id'] as String?,
      mediaUrls: rawUrls?.map((e) => e as String).toList() ?? const [],
      mediaTypes:
          rawTypes?.map((e) => _mediaTypeFromString(e as String)).toList() ??
              const [],
      visibility:
          _visibilityFromString(json['visibility'] as String? ?? 'public'),
      likesCount: (json['likes_count'] as int?) ?? 0,
      commentsCount: (json['comments_count'] as int?) ?? 0,
      sharesCount: (json['shares_count'] as int?) ?? 0,
      commentsDisabled: (json['comments_disabled'] as bool?) ?? false,
      location: json['location'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      author: json['profiles'] is Map<String, dynamic>
          ? UserModel.fromJson(json['profiles'] as Map<String, dynamic>)
          : null,
    );
  }

  Map<String, dynamic> toInsertJson() => {
        'user_id': userId,
        'type': type.name,
        'caption': caption,
        'challenge_keyword': challengeKeyword,
        'challenge_definition_id': challengeDefinitionId,
        'media_urls': mediaUrls,
        'media_types': mediaTypes.map((e) => e.name).toList(),
        'visibility': visibility.name,
        'comments_disabled': commentsDisabled,
        'location': location,
      };

  static PostType _postTypeFromString(String s) => PostType.values
      .firstWhere((e) => e.name == s, orElse: () => PostType.post);

  static MediaType _mediaTypeFromString(String s) => MediaType.values
      .firstWhere((e) => e.name == s, orElse: () => MediaType.image);

  static PostVisibility _visibilityFromString(String s) => PostVisibility.values
      .firstWhere((e) => e.name == s, orElse: () => PostVisibility.public);

  // Identity-based equality so Riverpod family providers (likes, comments)
  // keep their cached controllers across count-only updates of the same post.
  @override
  bool operator ==(Object other) => other is PostModel && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
