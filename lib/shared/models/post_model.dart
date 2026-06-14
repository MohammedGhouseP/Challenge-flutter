import 'user_model.dart';

/// Keyset-pagination cursor for post lists ordered by a timestamp then id.
/// [sortKey] is the value of the ORDER BY column of the last row already
/// seen (created_at for feeds, saved_at for the saved tab); [id] is that
/// row's post id, used as a stable tie-breaker.
typedef PostCursor = ({DateTime sortKey, String id});

enum PostType { post, challenge }

enum MediaType { image, video }

enum PostVisibility { public, private }

class PollOptionModel {
  final String id;
  final String text;
  final int votes;

  const PollOptionModel({
    required this.id,
    required this.text,
    this.votes = 0,
  });

  factory PollOptionModel.fromJson(Map<String, dynamic> json) =>
      PollOptionModel(
        id: json['id'] as String,
        text: json['text'] as String,
        votes: (json['votes'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'votes': votes,
      };
}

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
  final bool isPinned;
  final List<PollOptionModel> pollOptions;
  final String? myPollVoteOptionId;
  final String? quotedPostId;
  final PostModel? quotedPost;
  final String? location;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<UserModel> taggedUsers;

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
    this.isPinned = false,
    this.pollOptions = const [],
    this.myPollVoteOptionId,
    this.quotedPostId,
    this.quotedPost,
    this.location,
    required this.createdAt,
    DateTime? updatedAt,
    this.taggedUsers = const [],
    this.author,
  }) : updatedAt = updatedAt ?? createdAt;

  factory PostModel.fromJson(Map<String, dynamic> json) {
    final rawUrls = json['media_urls'] as List<dynamic>?;
    final rawTypes = json['media_types'] as List<dynamic>?;
    final createdAt = DateTime.parse(json['created_at'] as String);
    final rawUpdatedAt = json['updated_at'] as String?;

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
      isPinned: (json['is_pinned'] as bool?) ?? false,
      pollOptions: _pollOptions(json['poll_options']),
      myPollVoteOptionId: json['my_poll_vote_option_id'] as String?,
      quotedPostId: json['quoted_post_id'] as String?,
      quotedPost: json['quoted_post'] is Map<String, dynamic>
          ? PostModel.fromJson(json['quoted_post'] as Map<String, dynamic>)
          : null,
      location: json['location'] as String?,
      createdAt: createdAt,
      updatedAt:
          rawUpdatedAt == null ? createdAt : DateTime.parse(rawUpdatedAt),
      taggedUsers: _taggedUsers(json['post_tags']),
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
        'is_pinned': isPinned,
        'poll_options': pollOptions.isEmpty
            ? null
            : pollOptions.map((option) => option.toJson()).toList(),
        'quoted_post_id': quotedPostId,
        'location': location,
      };

  bool get isEdited => !updatedAt.isAtSameMomentAs(createdAt);

  PostModel copyWith({
    PostType? type,
    String? caption,
    String? challengeKeyword,
    String? challengeDefinitionId,
    List<String>? mediaUrls,
    List<MediaType>? mediaTypes,
    PostVisibility? visibility,
    int? likesCount,
    int? commentsCount,
    int? sharesCount,
    bool? commentsDisabled,
    bool? isPinned,
    List<PollOptionModel>? pollOptions,
    String? myPollVoteOptionId,
    bool clearMyPollVote = false,
    String? quotedPostId,
    bool clearQuotedPostId = false,
    PostModel? quotedPost,
    bool clearQuotedPost = false,
    String? location,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<UserModel>? taggedUsers,
    UserModel? author,
  }) =>
      PostModel(
        id: id,
        userId: userId,
        type: type ?? this.type,
        caption: caption ?? this.caption,
        challengeKeyword: challengeKeyword ?? this.challengeKeyword,
        challengeDefinitionId:
            challengeDefinitionId ?? this.challengeDefinitionId,
        mediaUrls: mediaUrls ?? this.mediaUrls,
        mediaTypes: mediaTypes ?? this.mediaTypes,
        visibility: visibility ?? this.visibility,
        likesCount: likesCount ?? this.likesCount,
        commentsCount: commentsCount ?? this.commentsCount,
        sharesCount: sharesCount ?? this.sharesCount,
        commentsDisabled: commentsDisabled ?? this.commentsDisabled,
        isPinned: isPinned ?? this.isPinned,
        pollOptions: pollOptions ?? this.pollOptions,
        myPollVoteOptionId: clearMyPollVote
            ? null
            : (myPollVoteOptionId ?? this.myPollVoteOptionId),
        quotedPostId:
            clearQuotedPostId ? null : (quotedPostId ?? this.quotedPostId),
        quotedPost: clearQuotedPost ? null : (quotedPost ?? this.quotedPost),
        location: location ?? this.location,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        taggedUsers: taggedUsers ?? this.taggedUsers,
        author: author ?? this.author,
      );

  static PostType _postTypeFromString(String s) => PostType.values
      .firstWhere((e) => e.name == s, orElse: () => PostType.post);

  static MediaType _mediaTypeFromString(String s) => MediaType.values
      .firstWhere((e) => e.name == s, orElse: () => MediaType.image);

  static PostVisibility _visibilityFromString(String s) => PostVisibility.values
      .firstWhere((e) => e.name == s, orElse: () => PostVisibility.public);

  static List<UserModel> _taggedUsers(dynamic raw) {
    if (raw is! List) return const [];
    final users = <UserModel>[];
    for (final item in raw) {
      if (item is! Map<String, dynamic>) continue;
      final profile = item['tagged_user'] ?? item['profiles'];
      if (profile is Map<String, dynamic>) {
        users.add(UserModel.fromJson(profile));
      }
    }
    return users;
  }

  static List<PollOptionModel> _pollOptions(dynamic raw) {
    if (raw is! List) return const [];
    final options = <PollOptionModel>[];
    for (final item in raw) {
      if (item is Map<String, dynamic>) {
        options.add(PollOptionModel.fromJson(item));
      } else if (item is Map) {
        options.add(PollOptionModel.fromJson(Map<String, dynamic>.from(item)));
      }
    }
    return options;
  }

  // Identity-based equality so Riverpod family providers (likes, comments)
  // keep their cached controllers across count-only updates of the same post.
  @override
  bool operator ==(Object other) => other is PostModel && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
