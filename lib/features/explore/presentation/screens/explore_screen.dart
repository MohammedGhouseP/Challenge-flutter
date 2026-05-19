import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/challenge_model.dart';
import '../providers/explore_provider.dart';
import '../widgets/post_grid_tile.dart';
import '../widgets/search_bar_widget.dart';
import '../widgets/search_results_view.dart';
import '../widgets/trending_challenge_chip.dart';
import 'post_modal_viewer.dart';

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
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
      ref.read(explorePostsProvider.notifier).loadMore();
    }
  }

  Future<void> _refresh() async {
    ref.invalidate(trendingChallengesProvider);
    ref.invalidate(growingChallengesProvider);
    await ref.read(explorePostsProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final isSearching =
        ref.watch(searchQueryProvider).trim().isNotEmpty;

    ref.listen(explorePostsProvider, (prev, next) {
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
            floating: true,
            snap: true,
            backgroundColor: AppColors.background,
            elevation: 0,
            scrolledUnderElevation: 0,
            titleSpacing: 16,
            title: Text('Explore', style: AppTextStyles.headingMedium),
            toolbarHeight: 56,
            bottom: const PreferredSize(
              preferredSize: Size.fromHeight(72),
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: SearchBarWidget(),
              ),
            ),
          ),
          if (isSearching)
            const SliverToBoxAdapter(child: SearchResultsView())
          else ...[
            const SliverToBoxAdapter(
              child: _ChallengeSection(stage: ChallengeStage.trending),
            ),
            const SliverToBoxAdapter(
              child: _ChallengeSection(stage: ChallengeStage.growing),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
                child: Text('✨ Discover Posts',
                    style: AppTextStyles.headingSmall),
              ),
            ),
            _ExploreGrid(scrollController: _scrollController),
          ],
          const SliverPadding(padding: EdgeInsets.only(bottom: 32)),
        ],
      ),
    );
  }
}

class _ChallengeSection extends ConsumerWidget {
  final ChallengeStage stage;
  const _ChallengeSection({required this.stage});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = stage == ChallengeStage.trending
        ? ref.watch(trendingChallengesProvider)
        : ref.watch(growingChallengesProvider);
    final title = stage == ChallengeStage.trending
        ? '🔥 Trending Challenges'
        : '⚡ Growing Challenges';

    return async.when(
      loading: () => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionHeader(title: title, onSeeAll: null),
            const SizedBox(height: 12),
            const _ChipRowSkeleton(),
          ],
        ),
      ),
      error: (_, __) => const SizedBox.shrink(),
      data: (list) {
        if (list.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _SectionHeader(
                  title: title,
                  onSeeAll: () {
                    // Future: dedicated index page. For now, no-op.
                  },
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 84,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: list.length,
                  itemBuilder: (_, i) => Padding(
                    padding:
                        EdgeInsets.only(right: i == list.length - 1 ? 0 : 10),
                    child: TrendingChallengeChip(
                      challenge: list[i],
                      onTap: () => context.push(
                          '/explore/challenge/${list[i].keyword}'),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final VoidCallback? onSeeAll;
  const _SectionHeader({required this.title, this.onSeeAll});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(title, style: AppTextStyles.headingSmall),
        ),
        if (onSeeAll != null)
          GestureDetector(
            onTap: onSeeAll,
            child: Text('See all', style: AppTextStyles.link),
          ),
      ],
    );
  }
}

class _ChipRowSkeleton extends StatelessWidget {
  const _ChipRowSkeleton();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 72,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: 3,
        itemBuilder: (_, i) => Container(
          width: 140,
          margin: EdgeInsets.only(right: i == 2 ? 0 : 10),
          decoration: BoxDecoration(
            color: AppColors.surfaceVariant,
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}

class _ExploreGrid extends ConsumerWidget {
  final ScrollController scrollController;
  const _ExploreGrid({required this.scrollController});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(explorePostsProvider);

    if (state.posts.isEmpty && state.isLoading) {
      return const SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: 1),
        sliver: SliverGrid(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 2,
            mainAxisSpacing: 2,
            childAspectRatio: 1,
          ),
          delegate: SliverChildBuilderDelegate(
            _gridSkeletonBuilder,
            childCount: 9,
          ),
        ),
      );
    }

    if (state.posts.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            children: [
              const Icon(Icons.image_search_outlined,
                  color: AppColors.muted, size: 64),
              const SizedBox(height: 12),
              Text('Nothing to discover yet.',
                  style: AppTextStyles.bodyMedium),
            ],
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 1),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 2,
          mainAxisSpacing: 2,
          childAspectRatio: 1,
        ),
        delegate: SliverChildBuilderDelegate(
          (_, i) {
            if (i >= state.posts.length) {
              return Container(
                color: AppColors.surfaceVariant,
                alignment: Alignment.center,
                child: const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor:
                        AlwaysStoppedAnimation<Color>(AppColors.primary),
                  ),
                ),
              );
            }
            final post = state.posts[i];
            return PostGridTile(
              post: post,
              onTap: () => PostModalViewer.open(context, post),
            );
          },
          childCount: state.posts.length + (state.hasMore ? 3 : 0),
        ),
      ),
    );
  }
}

Widget _gridSkeletonBuilder(BuildContext _, int __) =>
    Container(color: AppColors.surfaceVariant);
