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
import 'package:challenge_app/core/theme/app_icons.dart';

class PostCard extends ConsumerStatefulWidget {
  final PostModel post;
  const PostCard({super.key, required this.post});

  @override
  ConsumerState<PostCard> createState() => _PostCardState();
}

class _PostCardState extends ConsumerState<PostCard> {
  late PostModel _post;
  bool _deleted = false;

  @override
  void initState() {
    super.initState();
    _post = widget.post;
  }

  @override
  void didUpdateWidget(covariant PostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _post = widget.post;
  }

  void _setCommentCount(int count) {
    if (!mounted) return;
    setState(() => _post = _post.copyWith(commentsCount: count));
  }

  void _replacePost(PostModel post) {
    if (!mounted) return;
    setState(() => _post = post);
  }

  void _markDeleted() {
    if (!mounted) return;
    setState(() => _deleted = true);
  }

  void _onComment(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.transparent,
      builder: (_) => CommentBottomSheet(
        post: _post,
        onCommentsCountChanged: _setCommentCount,
      ),
    );
  }

  void _onShare(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.transparent,
      builder: (_) => ShareBottomSheet(post: _post),
    );
  }

  void _onSendAsChallenge(BuildContext context) {
    final firstMedia =
        _post.mediaUrls.isNotEmpty ? _post.mediaUrls.first : null;
    context.push(
      '/post-creation',
      extra: PostCreationArgs(
        type: PostType.challenge,
        prefilledMediaUrls: firstMedia == null ? null : [firstMedia],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_deleted) return const SizedBox.shrink();
    final post = _post;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PostHeader(
            post: post,
            onPostUpdated: _replacePost,
            onPostDeleted: _markDeleted,
          ),
          const SizedBox(height: 8),
          if (post.mediaUrls.isNotEmpty) ...[
            PostMediaView(
              post: post,
              onDoubleTapLike: () async {
                final like = ref.read(likeProvider(post));
                if (!like.isLiked) {
                  final ok = await ref.read(likeProvider(post).notifier).toggle();
                  if (!ok && context.mounted) {
                    Helpers.snack(context, 'Couldn\'t update your like.',
                        isError: true);
                  }
                }
              },
            ),
            const SizedBox(height: 4),
          ],
          if (post.pollOptions.isNotEmpty) ...[
            PollCard(post: post),
            const SizedBox(height: 4),
          ],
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
          if (post.taggedUsers.isNotEmpty) ...[
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                'with ${post.taggedUsers.take(2).map((user) => '@${user.username}').join(', ')}'
                '${post.taggedUsers.length > 2 ? ' and ${post.taggedUsers.length - 2} more' : ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.muted,
                ),
              ),
            ),
          ],
          if (post.quotedPostId != null || post.quotedPost != null) ...[
            const SizedBox(height: 8),
            QuotePostCard(post: post.quotedPost),
          ],
          const SizedBox(height: 6),
          _CommentPreview(post: post, onTap: () => _onComment(context)),
        ],
      ),
    );
  }
}

class PollCard extends ConsumerWidget {
  final PostModel post;

  const PollCard({super.key, required this.post});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(pollVoteProvider(post));
    final notifier = ref.read(pollVoteProvider(post).notifier);
    final votedOption = post.myPollVoteOptionId;
    final totalVotes = post.pollOptions.fold<int>(
      0,
      (total, option) => total + option.votes,
    );

    ref.listen<PollVoteState>(pollVoteProvider(post), (prev, next) {
      if (next.error != null && next.error != prev?.error) {
        Helpers.snack(context, next.error!, isError: true);
      }
    });

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.medium,
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final option in post.pollOptions) ...[
            votedOption == null
                ? _PollVoteButton(
                    text: option.text,
                    busy: state.busy,
                    onTap: () => notifier.vote(option.id),
                  )
                : _PollResultBar(
                    text: option.text,
                    votes: option.votes,
                    totalVotes: totalVotes,
                    selected: votedOption == option.id,
                  ),
            if (option != post.pollOptions.last) const SizedBox(height: 8),
          ],
          const SizedBox(height: 10),
          Text(
            '${Helpers.formatCount(totalVotes)} votes • Poll ends when post is deleted',
            style: AppTextStyles.caption.copyWith(color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

class _PollVoteButton extends StatelessWidget {
  final String text;
  final bool busy;
  final VoidCallback onTap;

  const _PollVoteButton({
    required this.text,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: busy ? null : onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(44),
        side: const BorderSide(color: AppColors.border),
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.medium),
      ),
      child: Text(text, style: AppTextStyles.titleMedium),
    );
  }
}

class _PollResultBar extends StatelessWidget {
  final String text;
  final int votes;
  final int totalVotes;
  final bool selected;

  const _PollResultBar({
    required this.text,
    required this.votes,
    required this.totalVotes,
    required this.selected,
  });

  @override
  Widget build(BuildContext context) {
    final percent = totalVotes == 0 ? 0.0 : votes / totalVotes;
    return ClipRRect(
      borderRadius: AppRadii.medium,
      child: Stack(
        children: [
          Container(
            height: 44,
            color: AppColors.surfaceVariant,
          ),
          FractionallySizedBox(
            widthFactor: percent.clamp(0, 1),
            child: Container(
              height: 44,
              color: (selected ? AppColors.primary : AppColors.muted)
                  .withValues(alpha: selected ? 0.28 : 0.14),
            ),
          ),
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.titleMedium,
                    ),
                  ),
                  if (selected) ...[
                    const Icon(AppIcons.check_rounded,
                        color: AppColors.primary, size: 18),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    '${(percent * 100).round()}%',
                    style: AppTextStyles.titleMedium,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class QuotePostCard extends StatelessWidget {
  final PostModel? post;

  const QuotePostCard({super.key, required this.post});

  @override
  Widget build(BuildContext context) {
    final quoted = post;
    if (quoted == null) {
      return _QuoteShell(
        child: Text(
          'Post no longer available',
          style: AppTextStyles.bodySmall.copyWith(color: AppColors.muted),
        ),
      );
    }
    final thumb = quoted.mediaUrls.isNotEmpty ? quoted.mediaUrls.first : null;
    return _QuoteShell(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (thumb != null) ...[
            ClipRRect(
              borderRadius: AppRadii.medium,
              child: Image.network(
                thumb,
                width: 58,
                height: 58,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  width: 58,
                  height: 58,
                  color: AppColors.surfaceVariant,
                ),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '@${quoted.author?.username ?? 'unknown'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  quoted.caption?.trim().isNotEmpty == true
                      ? quoted.caption!.trim()
                      : 'Original post',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuoteShell extends StatelessWidget {
  final Widget child;

  const _QuoteShell({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.medium,
        border: Border.all(color: AppColors.border),
      ),
      child: child,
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
