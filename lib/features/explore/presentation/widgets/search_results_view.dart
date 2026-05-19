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
import '../providers/explore_provider.dart';

class SearchResultsView extends ConsumerWidget {
  const SearchResultsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(searchQueryProvider);
    final async = ref.watch(searchResultsProvider);

    return async.when(
      loading: () => const _SearchSkeleton(),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
          child: Text('Search failed: $e',
              style: AppTextStyles.bodyMedium),
        ),
      ),
      data: (results) {
        if (results.kind == SearchResultsKind.idle) {
          return const SizedBox.shrink();
        }
        final empty = (results.kind == SearchResultsKind.users &&
                results.users.isEmpty) ||
            (results.kind == SearchResultsKind.hashtags &&
                results.hashtags.isEmpty);
        if (empty) return _Empty(query: query);

        if (results.kind == SearchResultsKind.hashtags) {
          return ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: results.hashtags.length,
            separatorBuilder: (_, __) =>
                const Divider(height: 1, color: AppColors.divider),
            itemBuilder: (_, i) => _HashtagRow(challenge: results.hashtags[i]),
          );
        }

        return ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: results.users.length,
          separatorBuilder: (_, __) =>
              const Divider(height: 1, color: AppColors.divider),
          itemBuilder: (_, i) => _UserRow(user: results.users[i]),
        );
      },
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
        decoration: BoxDecoration(
          gradient: AppColors.primaryGradient,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.emoji_events_rounded,
            color: Colors.white, size: 22),
      ),
      title: Text('#${challenge.keyword}',
          style: AppTextStyles.titleMedium),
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
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          trending ? '🔥 TRENDING' : '⚡ GROWING',
          style: AppTextStyles.caption.copyWith(
            color: trending ? AppColors.primary : AppColors.muted,
            fontWeight: FontWeight.w700,
            fontSize: 10,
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
        onTap: notifier.toggle,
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
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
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
                    valueColor:
                        AlwaysStoppedAnimation<Color>(AppColors.muted),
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
        color: Colors.transparent,
        child: InkWell(
          onTap: busy ? null : onTap,
          borderRadius: BorderRadius.circular(10),
          child: Ink(
            decoration: BoxDecoration(
              gradient: AppColors.primaryGradient,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: busy
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : Text('Follow',
                      style:
                          AppTextStyles.caption.copyWith(color: Colors.white)),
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
      highlightColor: const Color(0xFF333333),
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
                        decoration: BoxDecoration(
                          color: AppColors.surfaceVariant,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        height: 12,
                        width: 90,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceVariant,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 80,
                  height: 28,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceVariant,
                    borderRadius: BorderRadius.circular(10),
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
          const Icon(Icons.search_off_rounded,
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
