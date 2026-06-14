import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../shared/models/post_model.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class CreateTypeSheet extends StatelessWidget {
  const CreateTypeSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const CreateTypeSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(top: 4),
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text('Create', style: AppTextStyles.headingMedium),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(AppIcons.close_rounded,
                      color: AppColors.muted),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _OptionCard(
              icon: '📸',
              title: 'Create a Post',
              subtitle: 'Share photos or videos with your followers.',
              variant: _CardVariant.post,
              onTap: () {
                Navigator.pop(context);
                context.push(
                  '/post-creation',
                  extra: const PostCreationArgs(type: PostType.post),
                );
              },
            ),
            const SizedBox(height: 12),
            _OptionCard(
              icon: '🏆',
              title: 'Start a Challenge',
              subtitle: 'Set rules, a deadline, proof type, and voting.',
              variant: _CardVariant.challenge,
              onTap: () {
                Navigator.pop(context);
                context.push('/challenges/create');
              },
            ),
            const SizedBox(height: 12),
            _OptionCard(
              icon: '#',
              title: 'Post to a Hashtag Challenge',
              subtitle: 'Use the original lightweight challenge-post flow.',
              variant: _CardVariant.challenge,
              onTap: () {
                Navigator.pop(context);
                context.push(
                  '/post-creation',
                  extra: const PostCreationArgs(type: PostType.challenge),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

enum _CardVariant { post, challenge }

class _OptionCard extends StatelessWidget {
  final String icon;
  final String title;
  final String subtitle;
  final _CardVariant variant;
  final VoidCallback onTap;

  const _OptionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.variant,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isChallenge = variant == _CardVariant.challenge;
    return Material(
      color: AppColors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          height: 120,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isChallenge
                  ? [
                      AppColors.gradientStart.withValues(alpha: 0.30),
                      AppColors.gradientEnd.withValues(alpha: 0.30),
                    ]
                  : [
                      AppColors.surfaceVariant,
                      AppColors.surface,
                    ],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppColors.primary
                  .withValues(alpha: isChallenge ? 0.55 : 0.35),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  gradient: isChallenge
                      ? AppColors.primaryGradient
                      : LinearGradient(
                          colors: [
                            AppColors.primary.withValues(alpha: 0.35),
                            AppColors.primary.withValues(alpha: 0.15),
                          ],
                        ),
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: Text(icon, style: AppTextStyles.displayMedium),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      style: AppTextStyles.titleLarge.copyWith(
                        color: AppColors.onBackground,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.onSurface,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const Icon(AppIcons.chevron_right_rounded,
                  color: AppColors.onSurface),
            ],
          ),
        ),
      ),
    );
  }
}

class PostCreationArgs {
  final PostType type;
  final String? prefilledKeyword;
  final List<String>? prefilledMediaUrls;
  final PostModel? quotedPost;

  const PostCreationArgs({
    required this.type,
    this.prefilledKeyword,
    this.prefilledMediaUrls,
    this.quotedPost,
  });
}
