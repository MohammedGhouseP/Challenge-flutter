import 'user_model.dart';

class CommentModel {
  final String id;
  final String userId;
  final String postId;
  final String content;
  final DateTime createdAt;
  final UserModel? author;

  const CommentModel({
    required this.id,
    required this.userId,
    required this.postId,
    required this.content,
    required this.createdAt,
    this.author,
  });

  factory CommentModel.fromJson(Map<String, dynamic> json) => CommentModel(
        id: json['id'] as String,
        userId: json['user_id'] as String,
        postId: json['post_id'] as String,
        content: json['content'] as String,
        createdAt: DateTime.parse(json['created_at'] as String),
        author: json['profiles'] is Map<String, dynamic>
            ? UserModel.fromJson(json['profiles'] as Map<String, dynamic>)
            : null,
      );
}
