import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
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
    switch (n.type) {
      case NotificationType.like:
        return '@$username liked your post';
      case NotificationType.comment:
        return '@$username commented on your post';
      case NotificationType.follow:
        return '@$username started following you';
      case NotificationType.challenge:
        return '@$username joined a challenge';
      case NotificationType.share:
        return '@$username shared your post';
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
      case NotificationType.like:
      case NotificationType.comment:
      case NotificationType.share:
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
    final thumbnailUrl = post?.mediaUrls.isNotEmpty == true
        ? post!.mediaUrls.first
        : null;
    final showThumbnail = thumbnailUrl != null &&
        n.type != NotificationType.follow;

    return Material(
      color: unread
          ? const Color(0xFF1F1F2E)
          : AppColors.background,
      child: InkWell(
        onTap: () => _onTap(context, ref),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              _Avatar(notification: n, unread: unread),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      _spans(n),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      Helpers.timeAgo(n.createdAt),
                      style: AppTextStyles.caption.copyWith(fontSize: 11),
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
    );
  }

  TextSpan _spans(NotificationModel n) {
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
  final bool unread;
  const _Avatar({required this.notification, required this.unread});

  @override
  Widget build(BuildContext context) {
    final avatar = AvatarWidget(
      avatarUrl: notification.sender?.avatarUrl,
      fallbackText: notification.sender?.username,
      size: 42,
    );
    if (!unread) return avatar;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: const BoxDecoration(
        gradient: AppColors.primaryGradient,
        shape: BoxShape.circle,
      ),
      child: Container(
        padding: const EdgeInsets.all(1.5),
        decoration: const BoxDecoration(
          color: AppColors.background,
          shape: BoxShape.circle,
        ),
        child: avatar,
      ),
    );
  }
}
