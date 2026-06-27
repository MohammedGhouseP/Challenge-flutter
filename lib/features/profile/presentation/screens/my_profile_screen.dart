import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../shared/models/post_model.dart';
import '../../../../shared/models/user_model.dart';
import '../../../create/presentation/widgets/create_type_sheet.dart';
import '../../../home/presentation/providers/home_provider.dart';
import '../providers/profile_provider.dart';
import 'saved_posts_screen.dart';
import '../widgets/profile_header.dart';
import '../widgets/profile_posts_tab.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class MyProfileScreen extends ConsumerWidget {
  const MyProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myProfileProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: async.when(
        loading: () => const Center(
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
          ),
        ),
        error: (e, _) => _ProfileError(message: e.toString()),
        data: (user) => _Body(user: user),
      ),
    );
  }
}

class _ProfileError extends StatelessWidget {
  final String message;
  const _ProfileError({required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.threeXl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(AppIcons.error_outline,
                color: AppColors.textTertiary, size: 56),
            const SizedBox(height: AppSpacing.lg),
            Text('Couldn\'t load profile', style: AppTextStyles.headingSmall),
            const SizedBox(height: AppSpacing.sm),
            Text(
              message,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  final UserModel user;
  const _Body({required this.user});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(myProfileProvider);
    ref.invalidate(userPostsProvider((userId: user.id, type: PostType.post)));
    ref.invalidate(
        userPostsProvider((userId: user.id, type: PostType.challenge)));
    ref.invalidate(savedPostsProvider);
    ref.invalidate(savedPostFeedProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 3,
      child: RefreshIndicator(
        color: AppColors.primary,
        backgroundColor: AppColors.surface,
        onRefresh: () => _refresh(ref),
        child: NestedScrollView(
          headerSliverBuilder: (_, __) => [
            SliverAppBar(
              backgroundColor: AppColors.background,
              elevation: 0,
              pinned: true,
              floating: false,
              title:
                  Text('@${user.username}', style: AppTextStyles.headingSmall),
              actions: [
                IconButton(
                  icon: const Icon(AppIcons.add_box_outlined,
                      color: AppColors.onBackground),
                  onPressed: () => CreateTypeSheet.show(context),
                ),
                IconButton(
                  icon: const Icon(AppIcons.menu_rounded,
                      color: AppColors.onBackground),
                  onPressed: () => context.push('/profile/settings'),
                ),
              ],
            ),
            SliverToBoxAdapter(
              child: ProfileHeader(
                user: user,
                showOwnerInsights: true,
                actions: _EditButton(
                  onTap: () => context.push('/profile/edit'),
                ),
              ),
            ),
            SliverPersistentHeader(
              pinned: true,
              delegate: _TabBarDelegate(),
            ),
          ],
          body: TabBarView(
            children: [
              ProfilePostsTab(userId: user.id, type: PostType.post),
              ProfilePostsTab(userId: user.id, type: PostType.challenge),
              const SavedPostsScreen(),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditButton extends StatelessWidget {
  final VoidCallback onTap;
  const _EditButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 38,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: AppColors.border),
          shape: const RoundedRectangleBorder(
            borderRadius: AppRadii.medium,
          ),
          foregroundColor: AppColors.onSurface,
        ),
        child: Text('Edit Profile',
            style:
                AppTextStyles.titleMedium.copyWith(color: AppColors.onSurface)),
      ),
    );
  }
}

class _TabBarDelegate extends SliverPersistentHeaderDelegate {
  @override
  double get minExtent => 46;
  @override
  double get maxExtent => 46;

  @override
  Widget build(BuildContext _, double __, bool ___) {
    return Container(
      color: AppColors.background,
      child: TabBar(
        indicatorColor: AppColors.primary,
        labelColor: AppColors.primary,
        unselectedLabelColor: AppColors.muted,
        labelStyle: AppTextStyles.titleMedium,
        unselectedLabelStyle: AppTextStyles.titleMedium,
        indicatorWeight: 2,
        tabs: const [
          Tab(
            icon: Icon(AppIcons.grid_on_rounded, size: 22),
            iconMargin: EdgeInsets.zero,
            height: 38,
          ),
          Tab(
            icon: Icon(AppIcons.emoji_events_outlined, size: 22),
            iconMargin: EdgeInsets.zero,
            height: 38,
          ),
          Tab(
            icon: Icon(AppIcons.bookmark_border_rounded, size: 22),
            iconMargin: EdgeInsets.zero,
            height: 38,
          ),
        ],
      ),
    );
  }

  @override
  bool shouldRebuild(covariant SliverPersistentHeaderDelegate _) => false;
}
