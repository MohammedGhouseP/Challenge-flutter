import '../../shared/models/notification_model.dart';

String routeForNotificationPayload(Map<String, dynamic> data) {
  final explicitRoute = data['route'];
  if (explicitRoute is String && explicitRoute.startsWith('/')) {
    return explicitRoute;
  }

  return routeForNotificationFields(
    type: data['type'] as String?,
    senderId: data['sender_id'] as String?,
    postId: data['post_id'] as String?,
    challengeId: data['challenge_id'] as String?,
  );
}

String routeForNotificationModel(NotificationModel notification) {
  return routeForNotificationFields(
    type: notificationTypeToWireValue(notification.type),
    senderId: notification.senderId,
    postId: notification.postId,
    challengeId: notification.challengeId,
  );
}

String routeForNotificationFields({
  required String? type,
  String? senderId,
  String? postId,
  String? challengeId,
}) {
  switch (type) {
    case 'follow':
      if (senderId != null && senderId.isNotEmpty) return '/profile/$senderId';
      return '/notifications';
    case 'challenge_call':
      return '/challenge-calls';
    case 'challenge_voting_started':
      if (challengeId != null && challengeId.isNotEmpty) {
        return '/challenges/$challengeId/vote';
      }
      return '/notifications';
    case 'challenge_winner':
    case 'challenge_ending_soon':
      if (challengeId != null && challengeId.isNotEmpty) {
        return '/challenges/$challengeId';
      }
      return '/notifications';
    case 'like':
    case 'comment':
    case 'comment_reply':
    case 'share':
    case 'post_tag':
      if (postId != null && postId.isNotEmpty) {
        return '/notifications?post_id=$postId';
      }
      return '/notifications';
    default:
      return '/notifications';
  }
}

String notificationTypeToWireValue(NotificationType type) {
  switch (type) {
    case NotificationType.challengeWinner:
      return 'challenge_winner';
    case NotificationType.challengeVotingStarted:
      return 'challenge_voting_started';
    case NotificationType.challengeEndingSoon:
      return 'challenge_ending_soon';
    case NotificationType.postTag:
      return 'post_tag';
    case NotificationType.commentReply:
      return 'comment_reply';
    case NotificationType.challengeCall:
      return 'challenge_call';
    case NotificationType.like:
    case NotificationType.comment:
    case NotificationType.follow:
    case NotificationType.challenge:
    case NotificationType.share:
      return type.name;
  }
}
