import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../challenges/data/challenge_models.dart';
import '../../../challenges/providers/challenges_provider.dart'
    as challenge_providers;
import '../../../challenges/widgets/challenge_discovery_widgets.dart';
import '../../../profile/presentation/providers/profile_provider.dart';
import '../../../profile/presentation/widgets/suggested_users_row.dart';
import '../providers/explore_provider.dart';
import '../widgets/post_grid_tile.dart';
import '../widgets/search_bar_widget.dart';
import '../widgets/search_results_view.dart';
import 'post_modal_viewer.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

enum _ExploreTab { posts, challenges }

enum _ChallengeFilterMode { all, active, endingSoon, category }

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  final _scrollController = ScrollController();
  _ExploreTab _tab = _ExploreTab.posts;
  _ChallengeFilterMode _challengeFilter = _ChallengeFilterMode.all;
  String? _category;

  static const _allChallengeFilter =
      challenge_providers.ChallengeDiscoveryFilter(
    limit: 100,
  );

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
    if (_tab != _ExploreTab.posts || !_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 600) {
      ref.read(explorePostsProvider.notifier).loadMore();
    }
  }

  Future<void> _refresh() async {
    ref.invalidate(challenge_providers.unifiedChallengesProvider);
    ref.invalidate(challenge_providers.trendingChallengesProvider);
    ref.invalidate(trendingChallengesProvider);
    ref.invalidate(growingChallengesProvider);
    ref.invalidate(suggestedUsersProvider);
    await ref.read(explorePostsProvider.notifier).refresh();
  }

  challenge_providers.ChallengeDiscoveryFilter _activeChallengeFilter() {
    return switch (_challengeFilter) {
      _ChallengeFilterMode.active =>
        const challenge_providers.ChallengeDiscoveryFilter(
          status: ChallengeDefinitionStatus.active,
          limit: 50,
        ),
      _ChallengeFilterMode.endingSoon =>
        const challenge_providers.ChallengeDiscoveryFilter(
          endingSoon: true,
          limit: 50,
        ),
      _ChallengeFilterMode.category =>
        challenge_providers.ChallengeDiscoveryFilter(
          category: _category,
          limit: 50,
        ),
      _ChallengeFilterMode.all =>
        const challenge_providers.ChallengeDiscoveryFilter(limit: 50),
    };
  }

  Future<void> _selectCategory() async {
    try {
      final challenges = await ref.read(
        challenge_providers
            .unifiedChallengesProvider(_allChallengeFilter)
            .future,
      );
      final categories = challenges
          .map((item) => item.category?.trim())
          .whereType<String>()
          .where((item) => item.isNotEmpty)
          .toSet()
          .toList()
        ..sort();

      if (!mounted) return;
      if (categories.isEmpty) {
        Helpers.snack(context, 'No challenge categories yet.');
        return;
      }

      final selected = await showModalBottomSheet<String>(
        context: context,
        backgroundColor: AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        ),
        builder: (_) => SafeArea(
          child: ListView.separated(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: categories.length,
            separatorBuilder: (_, __) =>
                const Divider(height: 1, color: AppColors.divider),
            itemBuilder: (_, index) {
              final category = categories[index];
              return ListTile(
                title: Text(category, style: AppTextStyles.bodyLarge),
                trailing: category == _category
                    ? const Icon(AppIcons.check_rounded,
                        color: AppColors.primary)
                    : null,
                onTap: () => Navigator.pop(context, category),
              );
            },
          ),
        ),
      );

      if (selected == null || !mounted) return;
      setState(() {
        _tab = _ExploreTab.challenges;
        _challengeFilter = _ChallengeFilterMode.category;
        _category = selected;
      });
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (mounted) Helpers.snack(context, '$e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSearching = ref.watch(searchQueryProvider).trim().isNotEmpty;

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
          ),
          if (!isSearching)
            const SliverToBoxAdapter(
              child: SuggestedUsersRow(),
            ),
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 6, 16, 12),
              child: SearchBarWidget(),
            ),
          ),
          if (isSearching)
            const SliverToBoxAdapter(child: SearchResultsView())
          else ...[
            SliverToBoxAdapter(
              child: _ExploreTabs(
                selected: _tab,
                onChanged: (tab) => setState(() => _tab = tab),
              ),
            ),
            if (_tab == _ExploreTab.posts) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
                  child:
                      Text('Discover Posts', style: AppTextStyles.headingSmall),
                ),
              ),
              _ExploreGrid(scrollController: _scrollController),
            ] else ...[
              SliverToBoxAdapter(
                child: _ChallengeFilters(
                  selected: _challengeFilter,
                  category: _category,
                  onSelect: (filter) => setState(() {
                    _challengeFilter = filter;
                    if (filter != _ChallengeFilterMode.category) {
                      _category = null;
                    }
                  }),
                  onCategoryTap: _selectCategory,
                ),
              ),
              _ChallengeGrid(filter: _activeChallengeFilter()),
            ],
          ],
          const SliverPadding(padding: EdgeInsets.only(bottom: 32)),
        ],
      ),
    );
  }
}

class _ExploreTabs extends StatelessWidget {
  final _ExploreTab selected;
  final ValueChanged<_ExploreTab> onChanged;

  const _ExploreTabs({
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Container(
        height: 42,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            _TabButton(
              label: 'Posts',
              selected: selected == _ExploreTab.posts,
              onTap: () => onChanged(_ExploreTab.posts),
            ),
            _TabButton(
              label: 'Challenges',
              selected: selected == _ExploreTab.challenges,
              onTap: () => onChanged(_ExploreTab.challenges),
            ),
          ],
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: AppColors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(9),
          child: Ink(
            decoration: BoxDecoration(
              color: selected ? AppColors.primary : AppColors.transparent,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Center(
              child: Text(
                label,
                style: AppTextStyles.button.copyWith(
                  color: selected ? AppColors.white : AppColors.onSurface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChallengeFilters extends StatelessWidget {
  final _ChallengeFilterMode selected;
  final String? category;
  final ValueChanged<_ChallengeFilterMode> onSelect;
  final VoidCallback onCategoryTap;

  const _ChallengeFilters({
    required this.selected,
    required this.category,
    required this.onSelect,
    required this.onCategoryTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        children: [
          _FilterChip(
            label: 'All',
            selected: selected == _ChallengeFilterMode.all,
            onTap: () => onSelect(_ChallengeFilterMode.all),
          ),
          _FilterChip(
            label: 'Active',
            selected: selected == _ChallengeFilterMode.active,
            onTap: () => onSelect(_ChallengeFilterMode.active),
          ),
          _FilterChip(
            label: 'Ending Soon',
            selected: selected == _ChallengeFilterMode.endingSoon,
            onTap: () => onSelect(_ChallengeFilterMode.endingSoon),
          ),
          _FilterChip(
            label: category == null ? 'By Category' : category!,
            selected: selected == _ChallengeFilterMode.category,
            onTap: onCategoryTap,
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: AppColors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: selected ? AppColors.primary : AppColors.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected ? AppColors.primary : AppColors.border,
              ),
            ),
            child: Center(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption.copyWith(
                  color: selected ? AppColors.white : AppColors.onSurface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChallengeGrid extends ConsumerWidget {
  final challenge_providers.ChallengeDiscoveryFilter filter;

  const _ChallengeGrid({required this.filter});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async =
        ref.watch(challenge_providers.unifiedChallengesProvider(filter));
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 900 ? 3 : 2;

    return async.when(
      loading: () => SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        sliver: SliverGrid(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: columns == 3 ? 0.66 : 0.56,
          ),
          delegate: SliverChildBuilderDelegate(
            (_, __) => Container(
              decoration: BoxDecoration(
                color: AppColors.surfaceVariant,
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            childCount: 6,
          ),
        ),
      ),
      error: (e, _) => SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text('Could not load challenges: $e'),
        ),
      ),
      data: (items) {
        if (items.isEmpty) {
          return SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                children: [
                  const Icon(
                    AppIcons.emoji_events_outlined,
                    color: AppColors.muted,
                    size: 64,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No challenges match this filter.',
                    style: AppTextStyles.bodyMedium,
                  ),
                ],
              ),
            ),
          );
        }

        return SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: columns == 3 ? 0.66 : 0.56,
            ),
            delegate: SliverChildBuilderDelegate(
              (_, index) => ChallengeDiscoveryCard(challenge: items[index]),
              childCount: items.length,
            ),
          ),
        );
      },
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
              const Icon(AppIcons.image_search_outlined,
                  color: AppColors.muted, size: 64),
              const SizedBox(height: 12),
              Text('Nothing to discover yet.', style: AppTextStyles.bodyMedium),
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
