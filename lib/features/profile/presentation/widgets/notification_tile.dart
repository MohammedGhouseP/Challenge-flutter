import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/notification_model.dart';
import '../../../../shared/models/post_model.dart';
import '../../../../shared/widgets/avatar_widget.dart';
import '../../../explore/presentation/screens/post_modal_viewer.dart';
import '../providers/profile_provider.dart';

class NotificationTile extends ConsumerWidget {
  final NotificationModel notification;
  final PostModel? post;

  const NotificationTile({
    super.key,
    required this.notification,
    this.post,
  });

  String _description() {
    final n = notification;
    final username = n.sender?.username ?? 'someone';
    final challengeTitle = n.challengeTitle ?? 'the challenge';
    switch (n.type) {
      case NotificationType.like:
        return '@$username liked your post';
      case NotificationType.comment:
        return '@$username commented on your post';
      case NotificationType.commentReply:
        return '@$username replied to your comment';
      case NotificationType.follow:
        return '@$username started following you';
      case NotificationType.challenge:
        return '@$username joined a challenge';
      case NotificationType.challengeCall:
        return '@$username challenged you to a 1v1';
      case NotificationType.share:
        return '@$username shared your post';
      case NotificationType.postTag:
        return '@$username tagged you in a post';
      case NotificationType.challengeWinner:
        return 'You won $challengeTitle!';
      case NotificationType.challengeVotingStarted:
        return 'Voting started for $challengeTitle';
      case NotificationType.challengeEndingSoon:
        return '24h left in $challengeTitle';
    }
  }

  Future<void> _onTap(BuildContext context, WidgetRef ref) async {
    final n = notification;
    if (!n.isRead) {
      ref.read(notificationsProvider.notifier).markRead(n.id);
    }
    switch (n.type) {
      case NotificationType.follow:
        if (n.senderId != null) {
          if (context.mounted) context.push('/profile/${n.senderId}');
        }
        break;
      case NotificationType.challenge:
        final keyword = post?.challengeKeyword;
        if (keyword != null && context.mounted) {
          context.push('/explore/challenge/$keyword');
        }
        break;
      case NotificationType.challengeWinner:
      case NotificationType.challengeEndingSoon:
        if (n.challengeId != null && context.mounted) {
          context.push('/challenges/${n.challengeId}');
        }
        break;
      case NotificationType.challengeVotingStarted:
        if (n.challengeId != null && context.mounted) {
          context.push('/challenges/${n.challengeId}/vote');
        }
        break;
      case NotificationType.challengeCall:
        if (context.mounted) context.push('/challenge-calls');
        break;
      case NotificationType.like:
      case NotificationType.comment:
      case NotificationType.commentReply:
      case NotificationType.share:
      case NotificationType.postTag:
        if (post != null && context.mounted) {
          PostModalViewer.open(context, post!);
        }
        break;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = notification;
    final unread = !n.isRead;
    final thumbnailUrl =
        post?.mediaUrls.isNotEmpty == true ? post!.mediaUrls.first : null;
    final showThumbnail = thumbnailUrl != null &&
        n.type != NotificationType.follow &&
        !n.isChallengeLifecycle;

    return Material(
      color: unread ? AppColors.notificationUnread : AppColors.background,
      child: InkWell(
        onTap: () => _onTap(context, ref),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 72),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                _Avatar(notification: n),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text.rich(
                        _spans(n),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        Helpers.timeAgo(n.createdAt),
                        style: AppTextStyles.caption,
                      ),
                    ],
                  ),
                ),
                if (showThumbnail) ...[
                  const SizedBox(width: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: CachedNetworkImage(
                      imageUrl: thumbnailUrl,
                      width: 48,
                      height: 48,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => Container(
                        width: 48,
                        height: 48,
                        color: AppColors.surfaceVariant,
                      ),
                      errorWidget: (_, __, ___) => Container(
                        width: 48,
                        height: 48,
                        color: AppColors.surfaceVariant,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  TextSpan _spans(NotificationModel n) {
    if (n.isChallengeLifecycle) {
      return TextSpan(
        text: _description(),
        style: AppTextStyles.bodyMedium,
      );
    }

    final username = n.sender?.username ?? 'someone';
    final body = _description().substring('@$username'.length);
    return TextSpan(
      style: AppTextStyles.bodyMedium,
      children: [
        TextSpan(
          text: '@$username',
          style: AppTextStyles.titleMedium,
        ),
        TextSpan(text: body),
      ],
    );
  }
}

class _Avatar extends StatelessWidget {
  final NotificationModel notification;
  const _Avatar({required this.notification});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 48,
      height: 48,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AvatarWidget(
            avatarUrl: notification.sender?.avatarUrl,
            fallbackText: notification.sender?.username,
            size: 44,
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: _typeColor(notification.type),
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.background, width: 2),
              ),
              child: Icon(
                _typeIcon(notification.type),
                color: AppColors.white,
                size: 10,
              ),
            ),
          ),
        ],
      ),
    );
  }

  IconData _typeIcon(NotificationType type) {
    switch (type) {
      case NotificationType.like:
        return AppIcons.favorite_rounded;
      case NotificationType.comment:
      case NotificationType.commentReply:
        return AppIcons.chat_bubble_outline;
      case NotificationType.follow:
        return AppIcons.person_add_alt_rounded;
      case NotificationType.challenge:
      case NotificationType.challengeCall:
      case NotificationType.challengeWinner:
      case NotificationType.challengeVotingStarted:
      case NotificationType.challengeEndingSoon:
        return AppIcons.emoji_events_rounded;
      case NotificationType.share:
        return AppIcons.share_outlined;
      case NotificationType.postTag:
        return AppIcons.tag_rounded;
    }
  }

  Color _typeColor(NotificationType type) {
    switch (type) {
      case NotificationType.like:
        return AppColors.likeActive;
      case NotificationType.comment:
      case NotificationType.commentReply:
        return AppColors.accentBlue;
      case NotificationType.follow:
        return AppColors.brandPrimary;
      case NotificationType.challenge:
      case NotificationType.challengeCall:
      case NotificationType.challengeWinner:
      case NotificationType.challengeVotingStarted:
      case NotificationType.challengeEndingSoon:
        return AppColors.accentGold;
      case NotificationType.share:
        return AppColors.accentGreen;
      case NotificationType.postTag:
        return AppColors.accentAmber;
    }
  }
}
