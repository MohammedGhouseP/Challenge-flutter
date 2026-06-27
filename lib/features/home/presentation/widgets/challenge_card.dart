import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/challenge_model.dart';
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

class ChallengeCard extends ConsumerStatefulWidget {
  final PostModel post;
  const ChallengeCard({super.key, required this.post});

  @override
  ConsumerState<ChallengeCard> createState() => _ChallengeCardState();
}

class _ChallengeCardState extends ConsumerState<ChallengeCard> {
  late PostModel _post;
  bool _deleted = false;

  @override
  void initState() {
    super.initState();
    _post = widget.post;
  }

  @override
  void didUpdateWidget(covariant ChallengeCard oldWidget) {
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

  void _onJoin(BuildContext context) {
    final keyword = _post.challengeKeyword;
    if (keyword == null) return;
    context.push(
      '/post-creation',
      extra: PostCreationArgs(
        type: PostType.challenge,
        prefilledKeyword: keyword,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_deleted) return const SizedBox.shrink();
    final post = _post;
    final keyword = post.challengeKeyword ?? '';
    final challengeMeta = ref.watch(challengesBarProvider).maybeWhen(
          data: (list) => list.firstWhere(
            (c) => c.keyword.toLowerCase() == keyword.toLowerCase(),
            orElse: () => ChallengeModel(
              id: '',
              keyword: keyword,
              participantCount: 0,
              stage: ChallengeStage.growing,
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
            ),
          ),
          orElse: () => null,
        );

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
          Stack(
            children: [
              _ChallengeMedia(
                post: post,
                onDoubleTapLike: () async {
                  final like = ref.read(likeProvider(post));
                  if (!like.isLiked) {
                    final ok =
                        await ref.read(likeProvider(post).notifier).toggle();
                    if (!ok && context.mounted) {
                      Helpers.snack(context, 'Couldn\'t update your like.',
                          isError: true);
                    }
                  }
                },
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: _ChallengeBanner(
                  keyword: keyword,
                  stage: challengeMeta?.stage ?? ChallengeStage.growing,
                  participants: challengeMeta?.participantCount ?? 0,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _JoinRow(onJoin: () => _onJoin(context)),
          const SizedBox(height: 4),
          PostActionsRow(
            post: post,
            onComment: () => _onComment(context),
            onShare: () => _onShare(context),
            // Challenge cards intentionally hide the "send as challenge" CTA.
            onSendAsChallenge: null,
          ),
          if (post.caption != null && post.caption!.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            PostCaption(
              username: '@${post.author?.username ?? 'unknown'}',
              caption: post.caption!,
            ),
          ],
          if (post.commentsCount > 0 || post.commentsDisabled) ...[
            const SizedBox(height: 6),
            GestureDetector(
              onTap: () => _onComment(context),
              child: Text(
                post.commentsDisabled && post.commentsCount == 0
                    ? 'Comments are off'
                    : 'View all ${Helpers.formatCount(post.commentsCount)} comments',
                style: AppTextStyles.bodySmall,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ChallengeMedia extends StatelessWidget {
  final PostModel post;
  final VoidCallback onDoubleTapLike;

  const _ChallengeMedia({
    required this.post,
    required this.onDoubleTapLike,
  });

  @override
  Widget build(BuildContext context) {
    if (post.mediaUrls.isNotEmpty) {
      return PostMediaView(
        post: post,
        singleMediaOnly: true,
        onDoubleTapLike: onDoubleTapLike,
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onDoubleTap: onDoubleTapLike,
      child: AspectRatio(
        aspectRatio: 1,
        child: ClipRRect(
          borderRadius: AppRadii.large,
          child: Container(
            color: AppColors.surface,
            padding: const EdgeInsets.fromLTRB(18, 66, 18, 18),
            alignment: Alignment.center,
            child: Text(
              post.caption?.trim().isNotEmpty == true
                  ? post.caption!.trim()
                  : 'Text proof',
              textAlign: TextAlign.center,
              maxLines: 8,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.headingSmall.copyWith(
                color: AppColors.onBackground,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChallengeBanner extends StatelessWidget {
  final String keyword;
  final ChallengeStage stage;
  final int participants;

  const _ChallengeBanner({
    required this.keyword,
    required this.stage,
    required this.participants,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadii.lg)),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: const BoxDecoration(gradient: AppColors.primaryGradient),
        child: Row(
          children: [
            const Icon(AppIcons.emoji_events_rounded,
                color: AppColors.white, size: 18),
            const SizedBox(width: 6),
            Text(
              'CHALLENGE',
              style: AppTextStyles.caption.copyWith(
                color: AppColors.white,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '#$keyword',
                style:
                    AppTextStyles.titleMedium.copyWith(color: AppColors.white),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            _StageChip(stage: stage),
            const SizedBox(width: 6),
            _CountChip(count: participants),
          ],
        ),
      ),
    );
  }
}

class _StageChip extends StatelessWidget {
  final ChallengeStage stage;
  const _StageChip({required this.stage});

  @override
  Widget build(BuildContext context) {
    final trending = stage == ChallengeStage.trending;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.white.withValues(alpha: 0.2),
        borderRadius: AppRadii.medium,
      ),
      child: Text(
        trending ? '🔥 TRENDING' : '⚡ GROWING',
        style: AppTextStyles.caption.copyWith(
          color: AppColors.white,
        ),
      ),
    );
  }
}

class _CountChip extends StatelessWidget {
  final int count;
  const _CountChip({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.black.withValues(alpha: 0.3),
        borderRadius: AppRadii.medium,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(AppIcons.emoji_events, color: AppColors.white, size: 12),
          const SizedBox(width: 3),
          Text(
            '${Helpers.formatCount(count)} joined',
            style: AppTextStyles.caption.copyWith(
              color: AppColors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _JoinRow extends StatelessWidget {
  final VoidCallback onJoin;
  const _JoinRow({required this.onJoin});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Material(
        color: AppColors.transparent,
        child: InkWell(
          onTap: onJoin,
          borderRadius: AppRadii.large,
          child: Ink(
            decoration: const BoxDecoration(
              gradient: AppColors.primaryGradient,
              borderRadius: AppRadii.large,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(AppIcons.add_rounded,
                      color: AppColors.white, size: 18),
                  const SizedBox(width: 6),
                  Text(
                    'Join Challenge',
                    style:
                        AppTextStyles.button.copyWith(color: AppColors.white),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
