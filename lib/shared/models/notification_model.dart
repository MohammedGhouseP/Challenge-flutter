import 'user_model.dart';

enum NotificationType { like, comment, follow, challenge, share }

class NotificationModel {
  final String id;
  final String recipientId;
  final String? senderId;
  final NotificationType type;
  final String? postId;
  final bool isRead;
  final DateTime createdAt;
  final UserModel? sender;

  const NotificationModel({
    required this.id,
    required this.recipientId,
    this.senderId,
    required this.type,
    this.postId,
    this.isRead = false,
    required this.createdAt,
    this.sender,
  });

  factory NotificationModel.fromJson(Map<String, dynamic> json) =>
      NotificationModel(
        id: json['id'] as String,
        recipientId: json['recipient_id'] as String,
        senderId: json['sender_id'] as String?,
        type: _typeFromString(json['type'] as String),
        postId: json['post_id'] as String?,
        isRead: (json['is_read'] as bool?) ?? false,
        createdAt: DateTime.parse(json['created_at'] as String),
        sender: json['profiles'] is Map<String, dynamic>
            ? UserModel.fromJson(json['profiles'] as Map<String, dynamic>)
            : null,
      );

  static NotificationType _typeFromString(String s) =>
      NotificationType.values.firstWhere(
        (e) => e.name == s,
        orElse: () => NotificationType.like,
      );
}
