import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/post_model.dart';
import '../../../../shared/widgets/avatar_widget.dart';
import '../../../../shared/widgets/gradient_text.dart';
import '../../../chat/presentation/providers/chat_provider.dart';
import '../../../challenges/data/challenge_models.dart';
import '../../../challenges/providers/challenges_provider.dart'
    as structured_challenges;
import '../../../challenges/widgets/challenge_discovery_widgets.dart';
import '../../../profile/presentation/providers/profile_provider.dart';
import '../../../profile/presentation/widgets/suggested_users_row.dart';
import '../../../stories/providers/stories_provider.dart';
import '../../../stories/widgets/home_stories_row.dart';
import '../providers/home_provider.dart';
import '../widgets/challenge_card.dart';
import '../widgets/post_card.dart';
import '../widgets/post_shimmer.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 600) {
      ref.read(feedPostsProvider.notifier).loadMore();
    }
  }

  Future<void> _refresh() async {
    ref.invalidate(structured_challenges.trendingChallengesProvider);
    ref.invalidate(structured_challenges.challengeWinnerAnnouncementsProvider);
    ref.invalidate(storyGroupsProvider);
    ref.invalidate(challengesBarProvider);
    await ref.read(feedPostsProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final feed = ref.watch(feedPostsProvider);
    final winnerAnnouncements =
        ref.watch(structured_challenges.challengeWinnerAnnouncementsProvider);
    final chatUnread = ref.watch(unreadCountProvider).valueOrNull ?? 0;
    final notifUnread =
        ref.watch(unreadNotificationCountProvider).valueOrNull ?? 0;
    final totalBell = chatUnread + notifUnread;

    ref.listen(feedPostsProvider, (prev, next) {
      if (next.error != null && next.error != prev?.error) {
        Helpers.snack(context, next.error!, isError: true);
      }
    });

    return RefreshIndicator(
      color: AppColors.primary,
      backgroundColor: AppColors.surface,
      onRefresh: _refresh,
      child: CustomScrollView(
        controller: _scrollController,
        slivers: [
          SliverAppBar(
            pinned: true,
            backgroundColor: AppColors.background,
            elevation: 0,
            scrolledUnderElevation: 0,
            titleSpacing: 16,
            title: GradientText(
              AppConstants.appName,
              style: AppTextStyles.headingMedium,
            ),
            actions: [
              _NotificationBell(
                unreadCount: totalBell,
                onTap: () => context.push('/notifications'),
              ),
              const SizedBox(width: 8),
            ],
          ),
          const SliverToBoxAdapter(child: HomeStoriesRow()),
          const SliverToBoxAdapter(
            child: Divider(height: 1, color: AppColors.divider),
          ),
          const SliverToBoxAdapter(child: ChallengeBar()),
          const SliverToBoxAdapter(
            child: Divider(height: 1, color: AppColors.divider),
          ),
          winnerAnnouncements.maybeWhen(
            data: (items) => items.isEmpty
                ? const SliverToBoxAdapter(child: SizedBox.shrink())
                : SliverToBoxAdapter(
                    child: Column(
                      children: [
                        for (final challenge in items)
                          _WinnerAnnouncementCard(challenge: challenge),
                        const Divider(height: 1, color: AppColors.divider),
                      ],
                    ),
                  ),
            orElse: () => const SliverToBoxAdapter(child: SizedBox.shrink()),
          ),
          if (feed.posts.isEmpty && feed.isLoading)
            const SliverToBoxAdapter(child: FeedShimmer(count: 3))
          else if (feed.posts.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _EmptyFeed(onRetry: _refresh),
            )
          else
            SliverList.separated(
              itemCount: feed.posts.length + (feed.hasMore ? 1 : 0),
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, color: AppColors.divider),
              itemBuilder: (_, i) {
                if (i >= feed.posts.length) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor:
                              AlwaysStoppedAnimation<Color>(AppColors.primary),
                        ),
                      ),
                    ),
                  );
                }
                final post = feed.posts[i];
                return post.type == PostType.challenge
                    ? ChallengeCard(post: post)
                    : PostCard(post: post);
              },
            ),
          const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
        ],
      ),
    );
  }
}

class _WinnerAnnouncementCard extends StatelessWidget {
  final ChallengeDefinitionModel challenge;

  const _WinnerAnnouncementCard({required this.challenge});

  @override
  Widget build(BuildContext context) {
    final winner = challenge.winnerSubmission;
    final mediaUrl =
        winner?.mediaUrls.isNotEmpty == true ? winner!.mediaUrls.first : null;

    return Material(
      color: AppColors.background,
      child: InkWell(
        onTap: () => context.push('/challenges/${challenge.id}'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppColors.accentGold.withValues(alpha: 0.14),
                      borderRadius: AppRadii.full,
                    ),
                    child: Text(
                      'Winner announced',
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.accentGold,
                      ),
                    ),
                  ),
                  const Spacer(),
                  const Icon(AppIcons.chevron_right_rounded,
                      color: AppColors.muted),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  ClipRRect(
                    borderRadius: AppRadii.medium,
                    child: SizedBox(
                      width: 72,
                      height: 72,
                      child: mediaUrl == null || _isVideoUrl(mediaUrl)
                          ? Container(
                              color: AppColors.surfaceVariant,
                              alignment: Alignment.center,
                              child: const Icon(
                                AppIcons.workspace_premium_outlined,
                                color: AppColors.accentGold,
                              ),
                            )
                          : Image.network(
                              mediaUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  Container(color: AppColors.surfaceVariant),
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          challenge.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            AvatarWidget(
                              avatarUrl: winner?.user?.avatarUrl,
                              fallbackText: winner?.user?.username,
                              size: 26,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                winner == null
                                    ? 'Completed without a winner'
                                    : '@${winner.user?.username ?? 'unknown'} won with ${winner.voteCount} votes',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      ],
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

bool _isVideoUrl(String url) {
  final path = Uri.tryParse(url)?.path.toLowerCase() ?? url.toLowerCase();
  return path.endsWith('.mp4') ||
      path.endsWith('.mov') ||
      path.endsWith('.m4v') ||
      path.endsWith('.webm');
}

class _EmptyFeed extends StatelessWidget {
  final VoidCallback onRetry;
  const _EmptyFeed({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.threeXl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(AppIcons.inbox_outlined,
                color: AppColors.textTertiary, size: 64),
            const SizedBox(height: AppSpacing.lg),
            Text('Your feed is empty', style: AppTextStyles.headingMedium),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Follow people or create the first post to fill it up.',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.twoXl),
            const SizedBox(
              height: 156,
              child: SuggestedUsersRow(
                padding: EdgeInsets.symmetric(horizontal: 0),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(AppIcons.update_rounded, size: AppIconSizes.xs),
              label: const Text('Refresh'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.brandLight,
                textStyle: AppTextStyles.link,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.md,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotificationBell extends StatelessWidget {
  final int unreadCount;
  final VoidCallback onTap;

  const _NotificationBell({
    required this.unreadCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          const Icon(AppIcons.notifications_none_rounded,
              color: AppColors.onBackground),
          if (unreadCount > 0)
            Positioned(
              right: -2,
              top: -2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                decoration: BoxDecoration(
                  color: AppColors.error,
                  borderRadius: AppRadii.full,
                  border: Border.all(color: AppColors.background, width: 1.5),
                ),
                alignment: Alignment.center,
                child: Text(
                  unreadCount > 99 ? '99+' : '$unreadCount',
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.white,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
