import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/supabase/supabase_client.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/post_model.dart';
import '../../../../shared/widgets/avatar_widget.dart';
import '../../../profile/presentation/providers/profile_provider.dart';
import '../../../reports/data/reports_repository.dart';
import '../../../reports/presentation/widgets/report_bottom_sheet.dart';
import '../providers/home_provider.dart';

class PostHeader extends ConsumerWidget {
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
  Widget build(BuildContext context, WidgetRef ref) {
    final author = post.author;
    final username = author?.username ?? 'unknown';
    final displayName = author?.displayName;
    final tap = onAuthorTap ?? () => context.push('/profile/${post.userId}');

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
                  if (post.location != null &&
                      post.location!.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 12,
                          color: AppColors.muted,
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            post.location!.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.caption,
                          ),
                        ),
                      ],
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
            onPressed: onMoreTap ?? () => _showMoreMenu(context, ref),
            icon: const Icon(Icons.more_horiz_rounded,
                color: AppColors.muted, size: 22),
          ),
        ],
      ),
    );
  }

  void _showMoreMenu(BuildContext context, WidgetRef ref) {
    final isMine = post.userId == SupabaseService.currentUserId;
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
              leading:
                  const Icon(Icons.flag_outlined, color: AppColors.onSurface),
              title: Text('Report', style: AppTextStyles.bodyLarge),
              onTap: () {
                Navigator.pop(context);
                ReportBottomSheet.show(
                  context,
                  targetType: ReportTargetType.post,
                  targetId: post.id,
                );
              },
            ),
            if (!isMine)
              ListTile(
                leading: const Icon(Icons.person_remove_outlined,
                    color: AppColors.onSurface),
                title: Text('Unfollow', style: AppTextStyles.bodyLarge),
                onTap: () {
                  Navigator.pop(context);
                  _unfollowAuthor(context, ref);
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _unfollowAuthor(BuildContext context, WidgetRef ref) async {
    final username = post.author?.username ?? 'user';
    try {
      final repo = ref.read(profileRepositoryProvider);
      final unfollowed = await repo.unfollowUser(post.userId);
      if (!context.mounted) return;
      if (!unfollowed) {
        Helpers.snack(context, 'You are not following @$username.');
        return;
      }

      ref.invalidate(feedPostsProvider);
      ref.invalidate(myProfileProvider);
      ref.invalidate(userProfileProvider(post.userId));
      ref.invalidate(isFollowingProvider(post.userId));

      if (!context.mounted) return;
      Helpers.snack(context, 'Unfollowed @$username.');
    } catch (e) {
      if (context.mounted) {
        Helpers.snack(context, e.toString(), isError: true);
      }
    }
  }
}
