import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/post_model.dart';
import '../providers/home_provider.dart';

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

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Row(
        children: [
          _LikeButton(
            isLiked: like.isLiked,
            count: post.likesCount,
            onTap: notifier.toggle,
          ),
          const SizedBox(width: 8),
          _ActionButton(
            icon: Icons.chat_bubble_outline_rounded,
            label: Helpers.formatCount(post.commentsCount),
            onTap: onComment,
          ),
          const SizedBox(width: 8),
          _ActionButton(
            icon: Icons.send_outlined,
            label: Helpers.formatCount(post.sharesCount),
            onTap: onShare,
          ),
          const Spacer(),
          if (onSendAsChallenge != null)
            _GradientChip(
              icon: Icons.emoji_events_rounded,
              label: 'Send as Challenge',
              onTap: onSendAsChallenge!,
            ),
        ],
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
    duration: const Duration(milliseconds: 250),
  );
  late final Animation<double> _scale = Tween(begin: 1.0, end: 1.4)
      .chain(CurveTween(curve: Curves.easeOut))
      .animate(_ctrl)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _ctrl.reverse();
    });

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
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            ScaleTransition(
              scale: _scale,
              child: Icon(
                widget.isLiked
                    ? Icons.favorite_rounded
                    : Icons.favorite_outline_rounded,
                color: widget.isLiked ? AppColors.error : AppColors.onSurface,
                size: 26,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              Helpers.formatCount(widget.count),
              style: AppTextStyles.titleMedium,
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
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            Icon(icon, color: AppColors.onSurface, size: 24),
            const SizedBox(width: 6),
            Text(label, style: AppTextStyles.titleMedium),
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
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          decoration: BoxDecoration(
            gradient: AppColors.primaryGradient,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: Colors.white, size: 16),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: AppTextStyles.caption.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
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
