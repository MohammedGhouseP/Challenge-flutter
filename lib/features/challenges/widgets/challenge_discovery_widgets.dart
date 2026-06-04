import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_text_styles.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../core/utils/helpers.dart';
import '../data/challenge_models.dart';
import '../providers/challenges_provider.dart';

const double kTrendingDiscoveryScoreThreshold = 5;

String challengeTimeLabel(ChallengeDefinitionModel challenge) {
  final now = DateTime.now();
  if (challenge.status == ChallengeDefinitionStatus.completed) {
    return 'Completed';
  }
  if (challenge.status == ChallengeDefinitionStatus.voting) {
    return 'Voting open';
  }
  if (challenge.status == ChallengeDefinitionStatus.stopped) {
    return 'Stopped';
  }
  if (now.isBefore(challenge.startsAt)) {
    return 'Starts in ${_compactDuration(challenge.startsAt.difference(now))}';
  }
  if (now.isBefore(challenge.endsAt)) {
    return 'Ends in ${_compactDuration(challenge.endsAt.difference(now))}';
  }
  return 'Ended';
}

String _compactDuration(Duration duration) {
  if (duration.inDays >= 1) return '${duration.inDays}d';
  if (duration.inHours >= 1) return '${duration.inHours}h';
  if (duration.inMinutes >= 1) return '${duration.inMinutes}m';
  return 'now';
}

class ChallengeBar extends ConsumerWidget {
  const ChallengeBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final challenges = ref.watch(trendingChallengesProvider);

    return SizedBox(
      height: 118,
      child: challenges.when(
        loading: () => const _ChallengeBarSkeleton(),
        error: (_, __) => const SizedBox.shrink(),
        data: (items) {
          if (items.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'No structured challenges yet.',
                  style: AppTextStyles.bodySmall,
                ),
              ),
            );
          }
          return ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            itemCount: items.length,
            itemBuilder: (_, i) => Padding(
              padding: EdgeInsets.only(right: i == items.length - 1 ? 0 : 10),
              child: _ChallengeBarPill(
                challenge: items[i],
                onTap: () => context.push('/challenges/${items[i].id}'),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ChallengeBarPill extends StatelessWidget {
  final ChallengeDefinitionModel challenge;
  final VoidCallback onTap;

  const _ChallengeBarPill({
    required this.challenge,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final trending =
        challenge.discoveryScore > kTrendingDiscoveryScoreThreshold;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          width: 196,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: trending ? AppColors.primary : AppColors.border,
              width: trending ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      challenge.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.titleMedium,
                    ),
                  ),
                  if (trending) const _TrendingBadge(compact: true),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '#${challenge.hashtagKeyword ?? challenge.hashtag}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption.copyWith(color: AppColors.primary),
              ),
              const Spacer(),
              Row(
                children: [
                  const Icon(
                    Icons.group_outlined,
                    size: 14,
                    color: AppColors.muted,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    Helpers.formatCount(challenge.participantCount),
                    style: AppTextStyles.caption,
                  ),
                  const SizedBox(width: 10),
                  const Icon(
                    Icons.schedule_rounded,
                    size: 14,
                    color: AppColors.muted,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      challengeTimeLabel(challenge),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ChallengeDiscoveryCard extends ConsumerWidget {
  final ChallengeDefinitionModel challenge;

  const ChallengeDiscoveryCard({
    super.key,
    required this.challenge,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final participant =
        ref.watch(myChallengeParticipantProvider(challenge.id)).valueOrNull;
    final action = ref.watch(joinChallengeProvider(challenge.id));
    final isMine = challenge.creatorId == SupabaseService.currentUserId;
    final canJoin = !isMine && participant == null && challenge.isJoinable;
    final cover = challenge.coverUrl;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => context.push('/challenges/${challenge.id}'),
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: 1.8,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (cover == null || cover.isEmpty)
                        Container(
                          decoration: const BoxDecoration(
                            gradient: AppColors.primaryGradient,
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.emoji_events_outlined,
                            size: 42,
                            color: Colors.white,
                          ),
                        )
                      else
                        Image.network(
                          cover,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            color: AppColors.surfaceVariant,
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.broken_image_outlined,
                              color: AppColors.muted,
                            ),
                          ),
                        ),
                      Positioned(
                        left: 10,
                        top: 10,
                        child: _CategoryBadge(
                          label: challenge.category?.isNotEmpty == true
                              ? challenge.category!
                              : challenge.proofType.name,
                        ),
                      ),
                      if (challenge.discoveryScore >
                          kTrendingDiscoveryScoreThreshold)
                        const Positioned(
                          right: 10,
                          top: 10,
                          child: _TrendingBadge(),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        challenge.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.titleMedium,
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '#${challenge.hashtagKeyword ?? challenge.hashtag}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          const Icon(
                            Icons.group_outlined,
                            size: 15,
                            color: AppColors.muted,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${Helpers.formatCount(challenge.participantCount)} joined',
                            style: AppTextStyles.caption,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.schedule_rounded,
                            size: 15,
                            color: AppColors.muted,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              challengeTimeLabel(challenge),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.caption,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _InlineJoinButton(
                        label: _joinLabel(
                          isMine: isMine,
                          participant: participant,
                          challenge: challenge,
                        ),
                        loading: action.loading,
                        enabled: canJoin,
                        onTap: () async {
                          final ok = await ref
                              .read(
                                  joinChallengeProvider(challenge.id).notifier)
                              .join();
                          if (!context.mounted) return;
                          final state =
                              ref.read(joinChallengeProvider(challenge.id));
                          Helpers.snack(
                            context,
                            ok
                                ? 'Joined challenge.'
                                : state.error ?? 'Could not join challenge.',
                            isError: !ok,
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _joinLabel({
    required bool isMine,
    required ChallengeParticipantModel? participant,
    required ChallengeDefinitionModel challenge,
  }) {
    if (isMine) return 'Creator';
    if (participant != null) return 'Joined';
    if (challenge.isJoinable) return 'Join';
    if (challenge.status == ChallengeDefinitionStatus.voting) return 'Voting';
    if (challenge.status == ChallengeDefinitionStatus.completed) {
      return 'Completed';
    }
    if (DateTime.now().isBefore(challenge.startsAt)) return 'Upcoming';
    return 'Closed';
  }
}

class _InlineJoinButton extends StatelessWidget {
  final String label;
  final bool loading;
  final bool enabled;
  final VoidCallback onTap;

  const _InlineJoinButton({
    required this.label,
    required this.loading,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 36,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled && !loading ? onTap : null,
          borderRadius: BorderRadius.circular(10),
          child: Ink(
            decoration: BoxDecoration(
              gradient: enabled ? AppColors.primaryGradient : null,
              color: enabled ? null : AppColors.surfaceVariant,
              borderRadius: BorderRadius.circular(10),
              border: enabled ? null : Border.all(color: AppColors.border),
            ),
            child: Center(
              child: loading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : Text(
                      label,
                      style: AppTextStyles.caption.copyWith(
                        color: enabled ? Colors.white : AppColors.muted,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TrendingBadge extends StatelessWidget {
  final bool compact;

  const _TrendingBadge({this.compact = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 5 : 7,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.local_fire_department_rounded,
            size: 12,
            color: AppColors.primary,
          ),
          if (!compact) ...[
            const SizedBox(width: 3),
            Text(
              'Trending',
              style: AppTextStyles.caption.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w800,
                fontSize: 10,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CategoryBadge extends StatelessWidget {
  final String label;

  const _CategoryBadge({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.48),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.caption.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: 10,
        ),
      ),
    );
  }
}

class _ChallengeBarSkeleton extends StatelessWidget {
  const _ChallengeBarSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      itemCount: 4,
      itemBuilder: (_, i) => Container(
        width: 196,
        margin: EdgeInsets.only(right: i == 3 ? 0 : 10),
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant,
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    );
  }
}
