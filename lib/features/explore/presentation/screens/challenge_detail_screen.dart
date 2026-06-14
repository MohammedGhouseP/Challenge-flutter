import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/challenge_model.dart';
import '../../../../shared/models/post_model.dart';
import '../../../../shared/widgets/loading_widget.dart';
import '../../../create/presentation/widgets/create_type_sheet.dart';
import '../providers/explore_provider.dart';
import '../widgets/post_grid_tile.dart';
import 'post_modal_viewer.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class ChallengeDetailScreen extends ConsumerWidget {
  final String keyword;
  const ChallengeDetailScreen({super.key, required this.keyword});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(challengeDetailProvider(keyword));

    return Scaffold(
      backgroundColor: AppColors.background,
      body: async.when(
        loading: () => const Center(child: LoadingWidget()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Could not load #$keyword.\n$e',
                textAlign: TextAlign.center, style: AppTextStyles.bodyMedium),
          ),
        ),
        data: (data) => RefreshIndicator(
          color: AppColors.primary,
          backgroundColor: AppColors.surface,
          onRefresh: () async =>
              ref.invalidate(challengeDetailProvider(keyword)),
          child: CustomScrollView(
            slivers: [
              _Header(keyword: keyword, challenge: data.challenge),
              SliverToBoxAdapter(
                child: _StatsRow(
                  totalPosts: data.totalPosts,
                  participants:
                      data.challenge?.participantCount ?? data.totalPosts,
                  stage: data.challenge?.stage ?? ChallengeStage.growing,
                ),
              ),
              if (data.posts.isEmpty)
                SliverToBoxAdapter(
                  child: _EmptyState(
                    keyword: keyword,
                    onStart: () => context.push(
                      '/post-creation',
                      extra: PostCreationArgs(
                        type: PostType.challenge,
                        prefilledKeyword: keyword,
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 1),
                  sliver: SliverGrid(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 2,
                      mainAxisSpacing: 2,
                      childAspectRatio: 1,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (_, i) => PostGridTile(
                        post: data.posts[i],
                        onTap: () =>
                            PostModalViewer.open(context, data.posts[i]),
                      ),
                      childCount: data.posts.length,
                    ),
                  ),
                ),
              const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final String keyword;
  final ChallengeModel? challenge;
  const _Header({required this.keyword, required this.challenge});

  @override
  Widget build(BuildContext context) {
    final stage = challenge?.stage ?? ChallengeStage.growing;
    final trending = stage == ChallengeStage.trending;
    final participants = challenge?.participantCount ?? 0;

    return SliverAppBar(
      expandedHeight: 220,
      pinned: true,
      backgroundColor: AppColors.primary,
      leading: IconButton(
        icon: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: AppColors.black.withValues(alpha: 0.4),
            shape: BoxShape.circle,
          ),
          child: const Icon(AppIcons.arrow_back_rounded,
              color: AppColors.white, size: 18),
        ),
        onPressed: () => context.pop(),
      ),
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: const BoxDecoration(
            gradient: AppColors.primaryGradient,
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      trending ? '🔥 TRENDING' : '⚡ GROWING',
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.white,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  FittedBox(
                    child: Text(
                      '#$keyword',
                      style: AppTextStyles.displayMedium
                          .copyWith(color: AppColors.white),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '🏆 ${Helpers.formatCount(participants)} people joined',
                    style: AppTextStyles.bodyMedium.copyWith(
                        color: AppColors.white.withValues(alpha: 0.9)),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: 200,
                    height: 40,
                    child: OutlinedButton.icon(
                      icon: const Icon(AppIcons.add_rounded,
                          color: AppColors.white, size: 18),
                      label: Text(
                        'Join Challenge',
                        style: AppTextStyles.button
                            .copyWith(color: AppColors.white),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(
                            color: AppColors.white, width: 1.5),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        backgroundColor: AppColors.white.withValues(alpha: 0.1),
                      ),
                      onPressed: () => context.push(
                        '/post-creation',
                        extra: PostCreationArgs(
                          type: PostType.challenge,
                          prefilledKeyword: keyword,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  final int totalPosts;
  final int participants;
  final ChallengeStage stage;

  const _StatsRow({
    required this.totalPosts,
    required this.participants,
    required this.stage,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: _StatCard(
              label: 'Total posts',
              value: Helpers.formatCount(totalPosts),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _StatCard(
              label: 'Participants',
              value: Helpers.formatCount(participants),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _StatCard(
              label: 'Status',
              value: stage == ChallengeStage.trending
                  ? '🔥 Trending'
                  : '⚡ Growing',
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  const _StatCard({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value,
              style: AppTextStyles.titleLarge,
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(label, style: AppTextStyles.caption),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final String keyword;
  final VoidCallback onStart;
  const _EmptyState({required this.keyword, required this.onStart});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
      child: Column(
        children: [
          const Icon(AppIcons.emoji_events_outlined,
              color: AppColors.muted, size: 64),
          const SizedBox(height: 12),
          Text(
            'Be the first to join #$keyword! 🔥',
            textAlign: TextAlign.center,
            style: AppTextStyles.headingSmall,
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: Material(
              color: AppColors.transparent,
              child: InkWell(
                onTap: onStart,
                borderRadius: BorderRadius.circular(12),
                child: Ink(
                  decoration: BoxDecoration(
                    gradient: AppColors.primaryGradient,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Center(
                    child: Text('Start Challenge',
                        style: AppTextStyles.button
                            .copyWith(color: AppColors.white)),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
