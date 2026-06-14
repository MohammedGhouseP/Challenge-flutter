import 'post_model.dart';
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
  final bool isDeleted;
  final DateTime createdAt;
  final UserModel? sender;

  /// Eager-loaded shared post for `postShare` messages. Optional — when the
  /// query didn't include the join (or the post was deleted) this is null.
  final PostModel? sharedPost;

  const MessageModel({
    required this.id,
    required this.chatId,
    required this.senderId,
    this.content,
    this.type = MessageType.text,
    this.mediaUrl,
    this.sharedPostId,
    this.isRead = false,
    this.isDeleted = false,
    required this.createdAt,
    this.sender,
    this.sharedPost,
  });

  factory MessageModel.fromJson(Map<String, dynamic> json) {
    PostModel? sharedPost;
    final rawShared = json['shared_post'];
    if (rawShared is Map<String, dynamic>) {
      sharedPost = PostModel.fromJson(rawShared);
    }

    return MessageModel(
      id: json['id'] as String,
      chatId: json['chat_id'] as String,
      senderId: json['sender_id'] as String,
      content: json['content'] as String?,
      type: _typeFromString(json['type'] as String? ?? 'text'),
      mediaUrl: json['media_url'] as String?,
      sharedPostId: json['shared_post_id'] as String?,
      isRead: (json['is_read'] as bool?) ?? false,
      isDeleted: (json['is_deleted'] as bool?) ?? false,
      createdAt: DateTime.parse(json['created_at'] as String),
      sender: json['profiles'] is Map<String, dynamic>
          ? UserModel.fromJson(json['profiles'] as Map<String, dynamic>)
          : null,
      sharedPost: sharedPost,
    );
  }

  static MessageType _typeFromString(String s) {
    switch (s) {
      case 'text':
        return MessageType.text;
      case 'image':
        return MessageType.image;
      case 'video':
        return MessageType.video;
      case 'post_share':
        return MessageType.postShare;
      default:
        return MessageType.text;
    }
  }

  static String typeToWire(MessageType t) {
    switch (t) {
      case MessageType.text:
        return 'text';
      case MessageType.image:
        return 'image';
      case MessageType.video:
        return 'video';
      case MessageType.postShare:
        return 'post_share';
    }
  }

  MessageModel copyWith({
    String? content,
    bool? isRead,
    bool? isDeleted,
    UserModel? sender,
    PostModel? sharedPost,
  }) =>
      MessageModel(
        id: id,
        chatId: chatId,
        senderId: senderId,
        content: content ?? this.content,
        type: type,
        mediaUrl: mediaUrl,
        sharedPostId: sharedPostId,
        isRead: isRead ?? this.isRead,
        isDeleted: isDeleted ?? this.isDeleted,
        createdAt: createdAt,
        sender: sender ?? this.sender,
        sharedPost: sharedPost ?? this.sharedPost,
      );

  @override
  bool operator ==(Object other) => other is MessageModel && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
