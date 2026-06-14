import 'user_model.dart';

enum NotificationType {
  like,
  comment,
  commentReply,
  follow,
  challenge,
  challengeCall,
  share,
  postTag,
  challengeWinner,
  challengeVotingStarted,
  challengeEndingSoon,
}

class NotificationModel {
  final String id;
  final String recipientId;
  final String? senderId;
  final NotificationType type;
  final String? postId;
  final String? challengeId;
  final String? challengeTitle;
  final bool isRead;
  final DateTime createdAt;
  final UserModel? sender;

  const NotificationModel({
    required this.id,
    required this.recipientId,
    this.senderId,
    required this.type,
    this.postId,
    this.challengeId,
    this.challengeTitle,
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
        challengeId: json['challenge_id'] as String?,
        challengeTitle: json['challenge_title'] as String?,
        isRead: (json['is_read'] as bool?) ?? false,
        createdAt: DateTime.parse(json['created_at'] as String),
        sender: json['profiles'] is Map<String, dynamic>
            ? UserModel.fromJson(json['profiles'] as Map<String, dynamic>)
            : null,
      );

  bool get isChallengeLifecycle =>
      type == NotificationType.challengeWinner ||
      type == NotificationType.challengeVotingStarted ||
      type == NotificationType.challengeEndingSoon;

  static NotificationType _typeFromString(String s) {
    switch (s) {
      case 'challenge_winner':
        return NotificationType.challengeWinner;
      case 'challenge_voting_started':
        return NotificationType.challengeVotingStarted;
      case 'challenge_ending_soon':
        return NotificationType.challengeEndingSoon;
      case 'post_tag':
        return NotificationType.postTag;
      case 'comment_reply':
        return NotificationType.commentReply;
      case 'challenge_call':
        return NotificationType.challengeCall;
      default:
        return NotificationType.values.firstWhere(
          (e) => e.name == s,
          orElse: () => NotificationType.like,
        );
    }
  }
}
