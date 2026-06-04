import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/post_model.dart';
import '../../../create/presentation/widgets/create_type_sheet.dart';
import '../providers/home_provider.dart';
import 'comment_bottom_sheet.dart';
import 'post_actions_row.dart';
import 'post_caption.dart';
import 'post_header.dart';
import 'post_media_view.dart';
import 'share_bottom_sheet.dart';

class PostCard extends ConsumerWidget {
  final PostModel post;
  const PostCard({super.key, required this.post});

  void _onComment(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CommentBottomSheet(post: post),
    );
  }

  void _onShare(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ShareBottomSheet(post: post),
    );
  }

  void _onSendAsChallenge(BuildContext context) {
    final firstMedia = post.mediaUrls.isNotEmpty ? post.mediaUrls.first : null;
    context.push(
      '/post-creation',
      extra: PostCreationArgs(
        type: PostType.challenge,
        prefilledMediaUrls: firstMedia == null ? null : [firstMedia],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PostHeader(post: post),
          const SizedBox(height: 8),
          PostMediaView(
            post: post,
            onDoubleTapLike: () {
              final like = ref.read(likeProvider(post));
              if (!like.isLiked) {
                ref.read(likeProvider(post).notifier).toggle();
              }
            },
          ),
          const SizedBox(height: 4),
          PostActionsRow(
            post: post,
            onComment: () => _onComment(context),
            onShare: () => _onShare(context),
            onSendAsChallenge: post.type == PostType.post
                ? () => _onSendAsChallenge(context)
                : null,
          ),
          if (post.caption != null && post.caption!.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            PostCaption(
              username: '@${post.author?.username ?? 'unknown'}',
              caption: post.caption!,
            ),
          ],
          const SizedBox(height: 6),
          _CommentPreview(post: post, onTap: () => _onComment(context)),
        ],
      ),
    );
  }
}

class _CommentPreview extends StatelessWidget {
  final PostModel post;
  final VoidCallback onTap;

  const _CommentPreview({required this.post, required this.onTap});

  @override
  Widget build(BuildContext context) {
    if (post.commentsCount == 0 && !post.commentsDisabled) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: GestureDetector(
        onTap: onTap,
        child: Text(
          post.commentsDisabled && post.commentsCount == 0
              ? 'Comments are off'
              : 'View all ${Helpers.formatCount(post.commentsCount)} comments',
          style: AppTextStyles.bodySmall.copyWith(color: AppColors.muted),
        ),
      ),
    );
  }
}
