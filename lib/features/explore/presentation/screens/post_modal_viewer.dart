import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../shared/models/post_model.dart';
import '../../../home/presentation/widgets/challenge_card.dart';
import '../../../home/presentation/widgets/post_card.dart';
import '../../../home/presentation/widgets/post_shimmer.dart';
import '../providers/explore_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class PostModalViewer extends ConsumerWidget {
  final PostModel post;
  const PostModalViewer({super.key, required this.post});

  /// Push the modal with a fade + scale transition.
  static Future<void> open(BuildContext context, PostModel post) {
    return Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: AppColors.black87,
        transitionDuration: const Duration(milliseconds: 240),
        reverseTransitionDuration: const Duration(milliseconds: 200),
        pageBuilder: (_, __, ___) => PostModalViewer(post: post),
        transitionsBuilder: (_, anim, __, child) {
          final curved =
              CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
          return FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
  }

  Widget _postWidget(PostModel p) =>
      p.type == PostType.challenge ? ChallengeCard(post: p) : PostCard(post: p);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final similar = ref.watch(similarPostsProvider(post));

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          ListView(
            padding: EdgeInsets.only(
              top: MediaQuery.of(context).padding.top + 56,
              bottom: 40,
            ),
            children: [
              _postWidget(post),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    const Icon(AppIcons.auto_awesome_rounded,
                        color: AppColors.muted, size: 16),
                    const SizedBox(width: 6),
                    Text('Similar posts', style: AppTextStyles.bodySmall),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Divider(color: AppColors.divider, thickness: 1),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              similar.when(
                loading: () => const FeedShimmer(count: 2),
                error: (e, _) => Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: Text('Couldn\'t load similar posts.',
                        style: AppTextStyles.bodySmall),
                  ),
                ),
                data: (list) {
                  if (list.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(32, 24, 32, 48),
                      child: Column(
                        children: [
                          const Icon(AppIcons.sentiment_satisfied_outlined,
                              color: AppColors.muted, size: 48),
                          const SizedBox(height: 12),
                          Text('No similar posts yet.',
                              style: AppTextStyles.bodyMedium),
                        ],
                      ),
                    );
                  }
                  return Column(
                    children: [
                      for (final p in list) ...[
                        _postWidget(p),
                        const Divider(height: 1, color: AppColors.divider),
                      ],
                    ],
                  );
                },
              ),
            ],
          ),
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            left: 12,
            child: _CloseButton(onTap: () => Navigator.of(context).pop()),
          ),
        ],
      ),
    );
  }
}

class _CloseButton extends StatelessWidget {
  final VoidCallback onTap;
  const _CloseButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.black.withValues(alpha: 0.55),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: const Padding(
          padding: EdgeInsets.all(8),
          child: Icon(AppIcons.close_rounded, color: AppColors.white, size: 22),
        ),
      ),
    );
  }
}
