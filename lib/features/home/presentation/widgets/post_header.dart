import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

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
import 'package:challenge_app/core/theme/app_icons.dart';

class PostHeader extends ConsumerWidget {
  final PostModel post;
  final VoidCallback? onAuthorTap;
  final VoidCallback? onMoreTap;
  final ValueChanged<PostModel>? onPostUpdated;
  final VoidCallback? onPostDeleted;

  const PostHeader({
    super.key,
    required this.post,
    this.onAuthorTap,
    this.onMoreTap,
    this.onPostUpdated,
    this.onPostDeleted,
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
                          AppIcons.location_on_outlined,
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
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                Helpers.timeAgo(post.createdAt),
                style: AppTextStyles.bodySmall,
              ),
              if (post.isEdited)
                Text(
                  '(edited)',
                  style: AppTextStyles.caption,
                ),
            ],
          ),
          IconButton(
            onPressed: onMoreTap ?? () => _showMoreMenu(context, ref),
            icon: const Icon(AppIcons.more_horiz_rounded,
                color: AppColors.muted, size: 22),
          ),
        ],
      ),
    );
  }

  void _showMoreMenu(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      ),
      builder: (_) => _PostMoreSheet(
        parentContext: context,
        post: post,
        onPostUpdated: onPostUpdated,
        onPostDeleted: onPostDeleted,
      ),
    );
  }
}

class _PostMoreSheet extends ConsumerWidget {
  final BuildContext parentContext;
  final PostModel post;
  final ValueChanged<PostModel>? onPostUpdated;
  final VoidCallback? onPostDeleted;

  const _PostMoreSheet({
    required this.parentContext,
    required this.post,
    this.onPostUpdated,
    this.onPostDeleted,
  });

  Future<void> _sharePost(BuildContext context, WidgetRef ref) async {
    try {
      await ref
          .read(homeRepositoryProvider)
          .sharePost(postId: post.id, postOwnerId: post.userId);
      ref.read(feedPostsProvider.notifier).patchCounts(
            post.id,
            shares: post.sharesCount + 1,
          );
    } catch (_) {
      // Sharing should still open the platform sheet even if analytics fails.
    }

    final username = post.author?.username ?? 'someone';
    await SharePlus.instance.share(
      ShareParams(
        text: 'Check this out: ${_postDeepLink(post.id)}',
        subject: '@$username posted on DareDrop',
      ),
    );
  }

  Future<void> _confirmUnfollow(BuildContext context, WidgetRef ref) async {
    final username = post.author?.username ?? 'user';
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Unfollow @$username?', style: AppTextStyles.headingSmall),
        content: Text(
          'You\'ll stop seeing their posts in your next feed load.',
          style: AppTextStyles.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel', style: AppTextStyles.titleMedium),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'Unfollow',
              style: AppTextStyles.titleMedium.copyWith(
                color: AppColors.error,
              ),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;

    final unfollowed =
        await ref.read(isFollowingProvider(post.userId).notifier).unfollow();
    if (!context.mounted) return;
    if (unfollowed) {
      Helpers.snack(context, 'Unfollowed @$username.');
    } else {
      Helpers.snack(context, 'Could not unfollow @$username.', isError: true);
    }
  }

  Future<void> _togglePin(BuildContext context, WidgetRef ref) async {
    final nextPinned = !post.isPinned;
    try {
      final updated = await ref.read(homeRepositoryProvider).setPinnedPost(
            postId: post.id,
            pinned: nextPinned,
          );
      ref.invalidate(myProfileProvider);
      ref.invalidate(userPostsProvider((userId: post.userId, type: post.type)));
      await ref.read(feedPostsProvider.notifier).refresh();
      if (!context.mounted) return;
      if (updated != null) onPostUpdated?.call(updated);
      Helpers.snack(
        context,
        nextPinned ? 'Pinned to profile.' : 'Unpinned from profile.',
      );
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (context.mounted) Helpers.snack(context, e.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isMine = post.userId == SupabaseService.currentUserId;
    final followState = isMine
        ? const IsFollowingState()
        : ref.watch(isFollowingProvider(post.userId));
    final username = post.author?.username ?? 'user';

    return SafeArea(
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
            leading: const Icon(AppIcons.ios_share_rounded,
                color: AppColors.onSurface),
            title: Text('Share post', style: AppTextStyles.bodyLarge),
            onTap: () async {
              Navigator.pop(context);
              await _sharePost(parentContext, ref);
            },
          ),
          if (isMine) ...[
            if (post.type == PostType.post)
              ListTile(
                leading: Icon(
                  post.isPinned
                      ? AppIcons.push_pin_rounded
                      : AppIcons.push_pin_outlined,
                  color: AppColors.onSurface,
                ),
                title: Text(
                  post.isPinned ? 'Unpin from profile' : 'Pin to profile',
                  style: AppTextStyles.bodyLarge,
                ),
                onTap: () {
                  Navigator.pop(context);
                  _togglePin(parentContext, ref);
                },
              ),
            ListTile(
              leading: const Icon(AppIcons.edit_outlined,
                  color: AppColors.onSurface),
              title: Text('Edit post', style: AppTextStyles.bodyLarge),
              onTap: () async {
                Navigator.pop(context);
                final updated = await parentContext.push<PostModel>(
                  '/posts/${post.id}/edit',
                  extra: post,
                );
                if (!parentContext.mounted) return;
                if (updated != null) onPostUpdated?.call(updated);
              },
            ),
            ListTile(
              leading: const Icon(AppIcons.delete_outline_rounded,
                  color: AppColors.error),
              title: Text(
                'Delete post',
                style: AppTextStyles.bodyLarge.copyWith(
                  color: AppColors.error,
                ),
              ),
              onTap: () {
                Navigator.pop(context);
                _deletePost(parentContext, ref);
              },
            ),
          ] else ...[
            if (followState.isFollowing)
              ListTile(
                enabled: !followState.busy,
                leading: const Icon(AppIcons.person_remove_outlined,
                    color: AppColors.onSurface),
                title: Text(
                  'Unfollow @$username',
                  style: AppTextStyles.bodyLarge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () {
                  Navigator.pop(context);
                  _confirmUnfollow(parentContext, ref);
                },
              ),
            ListTile(
              leading: const Icon(AppIcons.flag_outlined,
                  color: AppColors.onSurface),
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
          ],
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Future<void> _deletePost(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Delete post?', style: AppTextStyles.headingSmall),
        content: Text(
          'This removes the post from your feed and profile.',
          style: AppTextStyles.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel', style: AppTextStyles.titleMedium),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'Delete',
              style: AppTextStyles.titleMedium.copyWith(
                color: AppColors.error,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    ref.read(feedPostsProvider.notifier).removePost(post.id);
    try {
      await ref.read(homeRepositoryProvider).deletePost(post.id);

      ref.invalidate(myProfileProvider);
      ref.invalidate(userPostsProvider((userId: post.userId, type: post.type)));
      ref.invalidate(savedPostFeedProvider);

      if (!context.mounted) return;
      onPostDeleted?.call();
      Helpers.snack(context, 'Post deleted.');
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      ref.read(feedPostsProvider.notifier).refresh();
      if (context.mounted) {
        Helpers.snack(context, e.toString(), isError: true);
      }
    }
  }
}

String _postDeepLink(String postId) => 'daredrop://post/$postId';
