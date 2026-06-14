import 'user_model.dart';
import 'message_model.dart';

enum ChatType { direct, group }

class ChatModel {
  final String id;
  final ChatType type;
  final String? name;
  final String? avatarUrl;
  final String? createdBy;
  final DateTime createdAt;

  /// Optional, populated by client-side joins.
  final List<UserModel> members;
  final MessageModel? lastMessage;
  final int unreadCount;

  const ChatModel({
    required this.id,
    this.type = ChatType.direct,
    this.name,
    this.avatarUrl,
    this.createdBy,
    required this.createdAt,
    this.members = const [],
    this.lastMessage,
    this.unreadCount = 0,
  });

  factory ChatModel.fromJson(Map<String, dynamic> json) => ChatModel(
        id: json['id'] as String,
        type: _typeFromString(json['type'] as String? ?? 'direct'),
        name: json['name'] as String?,
        avatarUrl: json['avatar_url'] as String?,
        createdBy: json['created_by'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
      );

  static ChatType _typeFromString(String s) => ChatType.values
      .firstWhere((e) => e.name == s, orElse: () => ChatType.direct);

  ChatModel copyWith({
    List<UserModel>? members,
    MessageModel? lastMessage,
    int? unreadCount,
  }) =>
      ChatModel(
        id: id,
        type: type,
        name: name,
        avatarUrl: avatarUrl,
        createdBy: createdBy,
        createdAt: createdAt,
        members: members ?? this.members,
        lastMessage: lastMessage ?? this.lastMessage,
        unreadCount: unreadCount ?? this.unreadCount,
      );
}
