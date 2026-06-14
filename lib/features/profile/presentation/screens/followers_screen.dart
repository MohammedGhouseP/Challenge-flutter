import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/user_model.dart';
import '../providers/profile_provider.dart';
import '../widgets/user_follow_tile.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class FollowersFollowingScreen extends ConsumerWidget {
  final String userId;
  final int initialTab;

  const FollowersFollowingScreen({
    super.key,
    required this.userId,
    required this.initialTab,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userProfileProvider(userId));

    return DefaultTabController(
      length: 2,
      initialIndex: initialTab,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.background,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(AppIcons.arrow_back_rounded,
                color: AppColors.onBackground),
            onPressed: () => context.pop(),
          ),
          title: profile.maybeWhen(
            data: (u) =>
                Text('@${u.username}', style: AppTextStyles.headingSmall),
            orElse: () => const SizedBox.shrink(),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(46),
            child: profile.maybeWhen(
              data: (u) => TabBar(
                indicatorColor: AppColors.primary,
                labelColor: AppColors.primary,
                unselectedLabelColor: AppColors.muted,
                labelStyle: AppTextStyles.titleMedium,
                unselectedLabelStyle: AppTextStyles.titleMedium,
                tabs: [
                  Tab(
                      text:
                          '${Helpers.formatCount(u.followersCount)} Followers'),
                  Tab(
                      text:
                          '${Helpers.formatCount(u.followingCount)} Following'),
                ],
              ),
              orElse: () => const SizedBox(height: 46),
            ),
          ),
        ),
        body: TabBarView(
          children: [
            _FollowList(
              future: ref.watch(followersProvider(userId)),
              emptyText: 'No followers yet',
            ),
            _FollowList(
              future: ref.watch(followingProvider(userId)),
              emptyText: 'Not following anyone yet',
            ),
          ],
        ),
      ),
    );
  }
}

class _FollowList extends StatelessWidget {
  final AsyncValue<List<UserModel>> future;
  final String emptyText;

  const _FollowList({required this.future, required this.emptyText});

  @override
  Widget build(BuildContext context) {
    return future.when(
      loading: () => const Center(
        child: CircularProgressIndicator(
          valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
        ),
      ),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(e.toString(), style: AppTextStyles.bodyMedium),
        ),
      ),
      data: (users) {
        if (users.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(AppIcons.people_outline_rounded,
                      color: AppColors.muted, size: 56),
                  const SizedBox(height: 12),
                  Text(emptyText, style: AppTextStyles.bodyMedium),
                ],
              ),
            ),
          );
        }
        return ListView.separated(
          itemCount: users.length,
          separatorBuilder: (_, __) =>
              const Divider(height: 1, color: AppColors.divider, indent: 70),
          itemBuilder: (_, i) => UserFollowTile(user: users[i]),
        );
      },
    );
  }
}
