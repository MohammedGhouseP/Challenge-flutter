import 'user_model.dart';

class CommentModel {
  final String id;
  final String userId;
  final String postId;
  final String? parentCommentId;
  final String content;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int likesCount;
  final int replyCount;
  final bool isLiked;
  final UserModel? author;

  const CommentModel({
    required this.id,
    required this.userId,
    required this.postId,
    this.parentCommentId,
    required this.content,
    required this.createdAt,
    DateTime? updatedAt,
    this.likesCount = 0,
    this.replyCount = 0,
    this.isLiked = false,
    this.author,
  }) : updatedAt = updatedAt ?? createdAt;

  factory CommentModel.fromJson(Map<String, dynamic> json) {
    final createdAt = DateTime.parse(json['created_at'] as String);
    final rawUpdatedAt = json['updated_at'] as String?;
    return CommentModel(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      postId: json['post_id'] as String,
      parentCommentId: json['parent_comment_id'] as String?,
      content: json['content'] as String,
      createdAt: createdAt,
      updatedAt:
          rawUpdatedAt == null ? createdAt : DateTime.parse(rawUpdatedAt),
      likesCount: (json['likes_count'] as int?) ?? 0,
      replyCount: (json['reply_count'] as int?) ?? 0,
      isLiked: (json['is_liked'] as bool?) ?? false,
      author: json['profiles'] is Map<String, dynamic>
          ? UserModel.fromJson(json['profiles'] as Map<String, dynamic>)
          : null,
    );
  }

  bool get isEdited => !updatedAt.isAtSameMomentAs(createdAt);

  CommentModel copyWith({
    String? content,
    DateTime? updatedAt,
    int? likesCount,
    int? replyCount,
    bool? isLiked,
    UserModel? author,
  }) =>
      CommentModel(
        id: id,
        userId: userId,
        postId: postId,
        parentCommentId: parentCommentId,
        content: content ?? this.content,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        likesCount: likesCount ?? this.likesCount,
        replyCount: replyCount ?? this.replyCount,
        isLiked: isLiked ?? this.isLiked,
        author: author ?? this.author,
      );
}
