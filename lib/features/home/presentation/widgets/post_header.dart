import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/post_model.dart';
import '../../../../shared/widgets/avatar_widget.dart';

class PostHeader extends StatelessWidget {
  final PostModel post;
  final VoidCallback? onAuthorTap;
  final VoidCallback? onMoreTap;

  const PostHeader({
    super.key,
    required this.post,
    this.onAuthorTap,
    this.onMoreTap,
  });

  @override
  Widget build(BuildContext context) {
    final author = post.author;
    final username = author?.username ?? 'unknown';
    final displayName = author?.displayName;
    final tap =
        onAuthorTap ?? () => context.push('/profile/${post.userId}');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        children: [
          GestureDetector(
            onTap: tap,
            child: AvatarWidget(
              avatarUrl: author?.avatarUrl,
              fallbackText: username,
              size: 38,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: GestureDetector(
              onTap: tap,
              behavior: HitTestBehavior.opaque,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '@$username',
                    style: AppTextStyles.titleMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (displayName != null && displayName.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      displayName,
                      style: AppTextStyles.bodySmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
          ),
          Text(
            Helpers.timeAgo(post.createdAt),
            style: AppTextStyles.bodySmall,
          ),
          IconButton(
            onPressed: onMoreTap ?? () => _showMoreMenu(context),
            icon: const Icon(Icons.more_horiz_rounded,
                color: AppColors.muted, size: 22),
          ),
        ],
      ),
    );
  }

  void _showMoreMenu(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.flag_outlined,
                  color: AppColors.onSurface),
              title: Text('Report', style: AppTextStyles.bodyLarge),
              onTap: () {
                Navigator.pop(context);
                Helpers.snack(context, 'Reported. Thanks for letting us know.');
              },
            ),
            ListTile(
              leading: const Icon(Icons.person_remove_outlined,
                  color: AppColors.onSurface),
              title: Text('Unfollow', style: AppTextStyles.bodyLarge),
              onTap: () {
                Navigator.pop(context);
                Helpers.snack(context, 'Unfollow coming soon.');
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
