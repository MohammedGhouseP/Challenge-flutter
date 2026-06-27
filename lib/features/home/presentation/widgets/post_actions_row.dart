import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/post_model.dart';
import '../providers/home_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class PostActionsRow extends ConsumerWidget {
  final PostModel post;
  final VoidCallback onComment;
  final VoidCallback onShare;
  final VoidCallback? onSendAsChallenge;

  const PostActionsRow({
    super.key,
    required this.post,
    required this.onComment,
    required this.onShare,
    this.onSendAsChallenge,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final like = ref.watch(likeProvider(post));
    final notifier = ref.read(likeProvider(post).notifier);
    final save = ref.watch(savePostProvider(post.id));
    final saveNotifier = ref.read(savePostProvider(post.id).notifier);

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.md),
      child: Row(
        children: [
          _LikeButton(
            isLiked: like.isLiked,
            count: post.likesCount,
            onTap: () async {
              final ok = await notifier.toggle();
              if (!ok && context.mounted) {
                Helpers.snack(context, 'Couldn\'t update your like.',
                    isError: true);
              }
            },
          ),
          const SizedBox(width: 20),
          _ActionButton(
            icon: AppIcons.chat_bubble_outline_rounded,
            label: Helpers.formatCount(post.commentsCount),
            onTap: onComment,
          ),
          const SizedBox(width: 20),
          _ActionButton(
            icon: AppIcons.send_outlined,
            label: Helpers.formatCount(post.sharesCount),
            onTap: onShare,
          ),
          const Spacer(),
          _BookmarkButton(
            isSaved: save.isSaved,
            onTap: save.busy
                ? null
                : () async {
                    final ok = await saveNotifier.toggle();
                    if (!ok && context.mounted) {
                      Helpers.snack(context, 'Couldn\'t update saved posts.',
                          isError: true);
                    }
                  },
          ),
          if (onSendAsChallenge != null) ...[
            const SizedBox(width: AppSpacing.sm),
            _GradientChip(
              icon: AppIcons.emoji_events_rounded,
              label: 'Send as Challenge',
              onTap: onSendAsChallenge!,
            ),
          ],
        ],
      ),
    );
  }
}

class _BookmarkButton extends StatelessWidget {
  final bool isSaved;
  final VoidCallback? onTap;

  const _BookmarkButton({
    required this.isSaved,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: isSaved ? 'Unsave' : 'Save',
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadii.medium,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Icon(
            isSaved
                ? AppIcons.bookmark_rounded
                : AppIcons.bookmark_outline_rounded,
            color: isSaved ? AppColors.primary : AppColors.onSurface,
            size: AppIconSizes.appBar,
          ),
        ),
      ),
    );
  }
}

class _LikeButton extends StatefulWidget {
  final bool isLiked;
  final int count;
  final VoidCallback onTap;

  const _LikeButton({
    required this.isLiked,
    required this.count,
    required this.onTap,
  });

  @override
  State<_LikeButton> createState() => _LikeButtonState();
}

class _LikeButtonState extends State<_LikeButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(begin: 1.0, end: 1.3),
      weight: 45,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 1.3, end: 1.0),
      weight: 55,
    ),
  ]).animate(CurvedAnimation(parent: _ctrl, curve: Curves.elasticOut));

  @override
  void didUpdateWidget(covariant _LikeButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isLiked != oldWidget.isLiked) {
      _ctrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: widget.onTap,
      borderRadius: AppRadii.medium,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            ScaleTransition(
              scale: _scale,
              child: Icon(
                widget.isLiked
                    ? AppIcons.favorite_rounded
                    : AppIcons.favorite_outline_rounded,
                color:
                    widget.isLiked ? AppColors.likeActive : AppColors.onSurface,
                size: AppIconSizes.appBar,
              ),
            ),
            const SizedBox(width: 6),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              transitionBuilder: (child, animation) {
                final offset = Tween<Offset>(
                  begin: const Offset(0, 0.45),
                  end: Offset.zero,
                ).animate(animation);
                return SlideTransition(
                  position: offset,
                  child: FadeTransition(opacity: animation, child: child),
                );
              },
              child: Text(
                Helpers.formatCount(widget.count),
                key: ValueKey(widget.count),
                style: AppTextStyles.labelSmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadii.medium,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            Icon(icon, color: AppColors.onSurface, size: AppIconSizes.appBar),
            const SizedBox(width: 6),
            Text(label, style: AppTextStyles.labelSmall),
          ],
        ),
      ),
    );
  }
}

class _GradientChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _GradientChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadii.extraLarge,
        child: Ink(
          decoration: const BoxDecoration(
            gradient: AppColors.primaryGradient,
            borderRadius: AppRadii.extraLarge,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: AppColors.white, size: 16),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
