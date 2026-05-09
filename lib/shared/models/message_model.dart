import 'user_model.dart';

enum MessageType { text, image, video, postShare }

class MessageModel {
  final String id;
  final String chatId;
  final String senderId;
  final String? content;
  final MessageType type;
  final String? mediaUrl;
  final String? sharedPostId;
  final bool isRead;
  final DateTime createdAt;
  final UserModel? sender;

  const MessageModel({
    required this.id,
    required this.chatId,
    required this.senderId,
    this.content,
    this.type = MessageType.text,
    this.mediaUrl,
    this.sharedPostId,
    this.isRead = false,
    required this.createdAt,
    this.sender,
  });

  factory MessageModel.fromJson(Map<String, dynamic> json) => MessageModel(
        id: json['id'] as String,
        chatId: json['chat_id'] as String,
        senderId: json['sender_id'] as String,
        content: json['content'] as String?,
        type: _typeFromString(json['type'] as String? ?? 'text'),
        mediaUrl: json['media_url'] as String?,
        sharedPostId: json['shared_post_id'] as String?,
        isRead: (json['is_read'] as bool?) ?? false,
        createdAt: DateTime.parse(json['created_at'] as String),
        sender: json['profiles'] is Map<String, dynamic>
            ? UserModel.fromJson(json['profiles'] as Map<String, dynamic>)
            : null,
      );

  static MessageType _typeFromString(String s) {
    switch (s) {
      case 'text':       return MessageType.text;
      case 'image':      return MessageType.image;
      case 'video':      return MessageType.video;
      case 'post_share': return MessageType.postShare;
      default:           return MessageType.text;
    }
  }

  static String typeToWire(MessageType t) {
    switch (t) {
      case MessageType.text:      return 'text';
      case MessageType.image:     return 'image';
      case MessageType.video:     return 'video';
      case MessageType.postShare: return 'post_share';
    }
  }
}
