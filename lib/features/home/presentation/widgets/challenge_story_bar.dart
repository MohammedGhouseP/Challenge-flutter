import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/challenge_model.dart';
import '../providers/home_provider.dart';

class ChallengeStoryBar extends ConsumerWidget {
  const ChallengeStoryBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final challenges = ref.watch(challengesBarProvider);

    return SizedBox(
      height: 90,
      child: challenges.when(
        loading: () => const _SkeletonRow(),
        error: (_, __) => const SizedBox.shrink(),
        data: (list) {
          if (list.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'No challenges yet — start one!',
                  style: AppTextStyles.bodySmall,
                ),
              ),
            );
          }
          return ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            itemCount: list.length,
            itemBuilder: (_, i) => Padding(
              padding: EdgeInsets.only(right: i == list.length - 1 ? 0 : 10),
              child: _ChallengePill(
                challenge: list[i],
                onTap: () =>
                    context.push('/home/challenge/${list[i].keyword}'),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ChallengePill extends StatelessWidget {
  final ChallengeModel challenge;
  final VoidCallback onTap;
  const _ChallengePill({required this.challenge, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final trending = challenge.stage == ChallengeStage.trending;

    final inner = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(14),
        border: trending
            ? null
            : Border.all(color: AppColors.border, width: 1.5),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                trending ? '🔥' : '⚡',
                style: const TextStyle(fontSize: 14),
              ),
              const SizedBox(width: 4),
              Text(
                '#${challenge.keyword}',
                style: AppTextStyles.titleMedium.copyWith(fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${Helpers.formatCount(challenge.participantCount)} joined',
            style: AppTextStyles.caption.copyWith(fontSize: 11),
          ),
        ],
      ),
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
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

class _SkeletonRow extends StatelessWidget {
  const _SkeletonRow();

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: 5,
      itemBuilder: (_, i) => Container(
        width: 110,
        margin: EdgeInsets.only(right: i == 4 ? 0 : 10),
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant,
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    );
  }
}
