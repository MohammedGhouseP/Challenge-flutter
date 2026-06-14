import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shimmer/shimmer.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/challenge_model.dart';
import '../providers/create_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class KeywordHintBanner extends ConsumerWidget {
  const KeywordHintBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final keyword = ref.watch(createControllerProvider).challengeKeyword;
    if (keyword.length < 3) return const SizedBox.shrink();

    final async = ref.watch(keywordHintProvider);

    return async.when(
      loading: () => const _ShimmerBanner(),
      error: (_, __) => const SizedBox.shrink(),
      data: (hint) {
        if (hint.keyword.length < 3) return const SizedBox.shrink();
        if (hint.isNew) return const _NewBanner();
        final c = hint.challenge!;
        return _ExistsBanner(challenge: c);
      },
    );
  }
}

class _ShimmerBanner extends StatelessWidget {
  const _ShimmerBanner();

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: AppColors.surfaceVariant,
      highlightColor: AppColors.backgroundTertiary,
      child: Container(
        height: 44,
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant,
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }
}

class _NewBanner extends StatelessWidget {
  const _NewBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.12),
        border: Border.all(
            color: AppColors.success.withValues(alpha: 0.4), width: 1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Text('✨', style: AppTextStyles.titleMedium),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              "New challenge! You'll be the first. Start it!",
              style:
                  AppTextStyles.bodyMedium.copyWith(color: AppColors.success),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExistsBanner extends StatelessWidget {
  final ChallengeModel challenge;
  const _ExistsBanner({required this.challenge});

  @override
  Widget build(BuildContext context) {
    final trending = challenge.stage == ChallengeStage.trending;
    final count = Helpers.formatCount(challenge.participantCount);
    final text = trending
        ? '🔥 #${challenge.keyword} is TRENDING! $count participants.'
        : '⚡ $count people are doing #${challenge.keyword}! Join the wave.';

    final inner = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        gradient: trending
            ? LinearGradient(
                colors: [
                  AppColors.gradientStart.withValues(alpha: 0.18),
                  AppColors.gradientEnd.withValues(alpha: 0.18),
                ],
              )
            : null,
        color: trending ? null : AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: trending
              ? AppColors.primary.withValues(alpha: 0.5)
              : AppColors.border,
          width: 1,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(text, style: AppTextStyles.bodyMedium),
          ),
          const Icon(AppIcons.chevron_right_rounded, color: AppColors.muted),
        ],
      ),
    );

    return Material(
      color: AppColors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.push('/explore/challenge/${challenge.keyword}'),
        child: inner,
      ),
    );
  }
}
