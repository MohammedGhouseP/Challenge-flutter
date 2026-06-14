import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/challenge_model.dart';

class TrendingChallengeChip extends StatelessWidget {
  final ChallengeModel challenge;
  final VoidCallback onTap;

  const TrendingChallengeChip({
    super.key,
    required this.challenge,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final trending = challenge.stage == ChallengeStage.trending;

    final inner = Container(
      width: 140,
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        gradient: trending ? AppColors.primaryGradient : null,
        color: trending ? null : AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.25),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                trending ? '🔥' : '⚡',
                style: AppTextStyles.bodyMedium,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '#${challenge.keyword}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.titleMedium.copyWith(
                    color: trending ? AppColors.white : AppColors.onBackground,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${Helpers.formatCount(challenge.participantCount)} joined',
            style: AppTextStyles.caption.copyWith(
              color: trending
                  ? AppColors.white.withValues(alpha: 0.85)
                  : AppColors.muted,
            ),
          ),
        ],
      ),
    );

    return Material(
      color: AppColors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: trending
            ? Container(
                padding: const EdgeInsets.all(1.5),
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(15.5),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: inner,
                ),
              )
            : inner,
      ),
    );
  }
}
