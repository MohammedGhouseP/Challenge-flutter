import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shimmer/shimmer.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/challenge_model.dart';
import '../../../../shared/models/user_model.dart';
import '../../../../shared/widgets/avatar_widget.dart';
import '../../../challenges/data/challenge_models.dart' as structured_models;
import '../../../challenges/providers/challenges_provider.dart'
    as structured_providers;
import '../../../challenges/widgets/challenge_discovery_widgets.dart';
import '../providers/explore_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class SearchResultsView extends ConsumerWidget {
  const SearchResultsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(searchQueryProvider);
    final async = ref.watch(searchResultsProvider);
    final structuredAsync =
        ref.watch(structured_providers.challengeSearchProvider(query));

    if (async.isLoading || structuredAsync.isLoading) {
      return const _SearchSkeleton();
    }

    final error = async.error ?? structuredAsync.error;
    if (error != null) {
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
          child: Text(
            'Search failed: $error',
            style: AppTextStyles.bodyMedium,
          ),
        ),
      );
    }

    final results = async.valueOrNull ?? SearchResults.empty;
    final structured = structuredAsync.valueOrNull ?? const [];
    if (results.kind == SearchResultsKind.idle && structured.isEmpty) {
      return const SizedBox.shrink();
    }

    final legacyEmpty =
        (results.kind == SearchResultsKind.users && results.users.isEmpty) ||
            (results.kind == SearchResultsKind.hashtags &&
                results.hashtags.isEmpty);
    if (structured.isEmpty && legacyEmpty) return _Empty(query: query);

    return ListView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        for (final challenge in structured) ...[
          _StructuredChallengeRow(challenge: challenge),
          const Divider(height: 1, color: AppColors.divider),
        ],
        if (results.kind == SearchResultsKind.hashtags)
          for (final challenge in results.hashtags) ...[
            _HashtagRow(challenge: challenge),
            const Divider(height: 1, color: AppColors.divider),
          ],
        if (results.kind == SearchResultsKind.users)
          for (final user in results.users) ...[
            _UserRow(user: user),
            const Divider(height: 1, color: AppColors.divider),
          ],
      ],
    );
  }
}

class _StructuredChallengeRow extends StatelessWidget {
  final structured_models.ChallengeDefinitionModel challenge;

  const _StructuredChallengeRow({required this.challenge});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: () => context.push('/challenges/${challenge.id}'),
      leading: ClipRRect(
        borderRadius: AppRadii.large,
        child: SizedBox(
          width: 44,
          height: 44,
          child: challenge.coverUrl == null || challenge.coverUrl!.isEmpty
              ? Container(
                  decoration: const BoxDecoration(
                    gradient: AppColors.primaryGradient,
                  ),
                  child: const Icon(
                    AppIcons.emoji_events_outlined,
                    color: AppColors.white,
                  ),
                )
              : Image.network(
                  challenge.coverUrl!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    color: AppColors.surfaceVariant,
                    child: const Icon(
                      AppIcons.broken_image_outlined,
                      color: AppColors.muted,
                    ),
                  ),
                ),
        ),
      ),
      title: Text(
        challenge.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.titleMedium,
      ),
      subtitle: Text(
        '#${challenge.hashtagKeyword ?? challenge.hashtag} - '
        '${Helpers.formatCount(challenge.participantCount)} joined - '
        '${challengeTimeLabel(challenge)}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.bodySmall,
      ),
      trailing: const Icon(
        AppIcons.chevron_right_rounded,
        color: AppColors.muted,
      ),
    );
  }
}

class _HashtagRow extends StatelessWidget {
  final ChallengeModel challenge;
  const _HashtagRow({required this.challenge});

  @override
  Widget build(BuildContext context) {
    final trending = challenge.stage == ChallengeStage.trending;
    return ListTile(
      onTap: () => context.push('/explore/challenge/${challenge.keyword}'),
      leading: Container(
        width: 44,
        height: 44,
        decoration: const BoxDecoration(
          gradient: AppColors.primaryGradient,
          borderRadius: AppRadii.large,
        ),
        child: const Icon(AppIcons.emoji_events_rounded,
            color: AppColors.white, size: 22),
      ),
      title: Text('#${challenge.keyword}', style: AppTextStyles.titleMedium),
      subtitle: Text(
        '${Helpers.formatCount(challenge.participantCount)} joined',
        style: AppTextStyles.bodySmall,
      ),
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: trending
              ? AppColors.primary.withValues(alpha: 0.15)
              : AppColors.surfaceVariant,
          borderRadius: AppRadii.medium,
        ),
        child: Text(
          trending ? '🔥 TRENDING' : '⚡ GROWING',
          style: AppTextStyles.caption.copyWith(
            color: trending ? AppColors.primary : AppColors.muted,
          ),
        ),
      ),
    );
  }
}

class _UserRow extends ConsumerWidget {
  final UserModel user;
  const _UserRow({required this.user});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final follow = ref.watch(followStateProvider(user.id));
    final notifier = ref.read(followStateProvider(user.id).notifier);

    return ListTile(
      onTap: () => context.push('/profile/${user.id}'),
      leading: AvatarWidget(
        avatarUrl: user.avatarUrl,
        fallbackText: user.username,
        size: 44,
      ),
      title: Text('@${user.username}', style: AppTextStyles.titleMedium),
      subtitle: Text(
        '${user.displayName ?? user.username} · '
        '${Helpers.formatCount(user.followersCount)} followers',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.bodySmall,
      ),
      trailing: _FollowButton(
        isFollowing: follow.isFollowing,
        busy: follow.busy,
        onTap: () async {
          final wasFollowing = follow.isFollowing;
          final ok = await notifier.toggle();
          if (!ok && context.mounted) {
            Helpers.snack(
              context,
              'Could not ${wasFollowing ? 'unfollow' : 'follow'} '
              '@${user.username}.',
              isError: true,
            );
          }
        },
      ),
    );
  }
}

class _FollowButton extends StatelessWidget {
  final bool isFollowing;
  final bool busy;
  final VoidCallback onTap;

  const _FollowButton({
    required this.isFollowing,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const width = 96.0;

    if (isFollowing) {
      return SizedBox(
        width: width,
        height: 34,
        child: OutlinedButton(
          onPressed: busy ? null : onTap,
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: AppColors.border),
            shape: const RoundedRectangleBorder(
              borderRadius: AppRadii.medium,
            ),
            foregroundColor: AppColors.onSurface,
            padding: EdgeInsets.zero,
          ),
          child: busy
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(AppColors.muted),
                  ),
                )
              : Text('Following',
                  style: AppTextStyles.caption
                      .copyWith(color: AppColors.onSurface)),
        ),
      );
    }

    return SizedBox(
      width: width,
      height: 34,
      child: Material(
        color: AppColors.transparent,
        child: InkWell(
          onTap: busy ? null : onTap,
          borderRadius: AppRadii.medium,
          child: Ink(
            decoration: const BoxDecoration(
              gradient: AppColors.primaryGradient,
              borderRadius: AppRadii.medium,
            ),
            child: Center(
              child: busy
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(AppColors.white),
                      ),
                    )
                  : Text('Follow',
                      style: AppTextStyles.caption
                          .copyWith(color: AppColors.white)),
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchSkeleton extends StatelessWidget {
  const _SearchSkeleton();

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: AppColors.surfaceVariant,
      highlightColor: AppColors.backgroundTertiary,
      child: Column(
        children: List.generate(
          6,
          (_) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(
                    color: AppColors.surfaceVariant,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 14,
                        width: 140,
                        decoration: const BoxDecoration(
                          color: AppColors.surfaceVariant,
                          borderRadius: AppRadii.small,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        height: 12,
                        width: 90,
                        decoration: const BoxDecoration(
                          color: AppColors.surfaceVariant,
                          borderRadius: AppRadii.small,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 80,
                  height: 28,
                  decoration: const BoxDecoration(
                    color: AppColors.surfaceVariant,
                    borderRadius: AppRadii.medium,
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

class _Empty extends StatelessWidget {
  final String query;
  const _Empty({required this.query});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
      child: Column(
        children: [
          const Icon(AppIcons.search_off_rounded,
              color: AppColors.muted, size: 64),
          const SizedBox(height: 12),
          Text(
            "No results for '$query'",
            textAlign: TextAlign.center,
            style: AppTextStyles.bodyLarge,
          ),
          const SizedBox(height: 4),
          Text(
            'Try a different keyword or username.',
            textAlign: TextAlign.center,
            style: AppTextStyles.bodySmall,
          ),
        ],
      ),
    );
  }
}
