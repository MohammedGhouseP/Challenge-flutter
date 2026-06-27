import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/supabase/supabase_client.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/post_model.dart';
import '../../../../shared/models/user_model.dart';
import '../../../chat/presentation/providers/chat_provider.dart';
import '../../../explore/presentation/providers/explore_provider.dart';
import '../../../home/presentation/providers/home_provider.dart';
import '../../../reports/data/reports_repository.dart';
import '../../../reports/presentation/widgets/report_bottom_sheet.dart';
import '../providers/profile_provider.dart';
import '../widgets/profile_header.dart';
import '../widgets/profile_posts_tab.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class UserProfileScreen extends ConsumerWidget {
  final String userId;
  const UserProfileScreen({super.key, required this.userId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // If a user lands on their own /profile/:id, redirect to /profile.
    final me = SupabaseService.currentUserId;
    if (me == userId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) context.go('/profile');
      });
    }

    final async = ref.watch(userProfileProvider(userId));

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(AppIcons.arrow_back_rounded,
              color: AppColors.onBackground),
          onPressed: () => context.pop(),
        ),
        title: async.maybeWhen(
          data: (u) =>
              Text('@${u.username}', style: AppTextStyles.headingSmall),
          orElse: () => const SizedBox.shrink(),
        ),
        actions: [
          async.maybeWhen(
            data: (user) => _ProfileOverflowMenu(user: user),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
      body: async.when(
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
        data: (user) => _Body(user: user),
      ),
    );
  }
}

enum _ProfileAction { report, block }

class _ProfileOverflowMenu extends ConsumerWidget {
  final UserModel user;
  const _ProfileOverflowMenu({required this.user});

  Future<void> _block(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        title:
            Text('Block @${user.username}?', style: AppTextStyles.headingSmall),
        content: Text(
          'You will stop seeing each other\'s posts. They will not be able to view your profile.',
          style: AppTextStyles.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child:
                const Text('Block', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await ref.read(profileRepositoryProvider).blockUser(user.id);
      ref.invalidate(feedPostsProvider);
      ref.invalidate(explorePostsProvider);
      ref.invalidate(isFollowingProvider(user.id));
      if (!context.mounted) return;
      Helpers.snack(context, '@${user.username} blocked.');
      context.pop();
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (context.mounted) {
        Helpers.snack(context, e.toString(), isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<_ProfileAction>(
      color: AppColors.surface,
      icon:
          const Icon(AppIcons.more_vert_rounded, color: AppColors.onBackground),
      onSelected: (action) {
        switch (action) {
          case _ProfileAction.report:
            ReportBottomSheet.show(
              context,
              targetType: ReportTargetType.user,
              targetId: user.id,
            );
          case _ProfileAction.block:
            _block(context, ref);
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: _ProfileAction.report,
          child: Text('Report user', style: AppTextStyles.bodyMedium),
        ),
        PopupMenuItem(
          value: _ProfileAction.block,
          child: Text(
            'Block user',
            style: AppTextStyles.bodyMedium.copyWith(color: AppColors.error),
          ),
        ),
      ],
    );
  }
}

class _Body extends ConsumerWidget {
  final UserModel user;
  const _Body({required this.user});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final followState = ref.watch(isFollowingProvider(user.id));
    final hidePrivateGrid = user.isPrivate && !followState.isFollowing;

    final actions = _ActionRow(user: user);

    return DefaultTabController(
      length: 2,
      child: NestedScrollView(
        headerSliverBuilder: (_, __) => [
          SliverToBoxAdapter(
            child: ProfileHeader(user: user, actions: actions),
          ),
          if (!hidePrivateGrid)
            SliverPersistentHeader(
              pinned: true,
              delegate: _TabBarDelegate(),
            ),
        ],
        body: hidePrivateGrid
            ? const _PrivateLockState()
            : TabBarView(
                children: [
                  ProfilePostsTab(userId: user.id, type: PostType.post),
                  ProfilePostsTab(userId: user.id, type: PostType.challenge),
                ],
              ),
      ),
    );
  }
}

class _ActionRow extends ConsumerWidget {
  final UserModel user;
  const _ActionRow({required this.user});

  Future<void> _openChat(BuildContext context, WidgetRef ref) async {
    try {
      final chatId = await ref
          .read(chatRepositoryProvider)
          .fetchOrCreateDirectChat(user.id);
      if (!context.mounted) return;
      context.push('/chat/$chatId');
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (context.mounted) {
        Helpers.snack(context, e.toString(), isError: true);
      }
    }
  }

  Future<void> _confirmUnfollow(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Unfollow @${user.username}?',
            style: AppTextStyles.headingSmall),
        content: Text(
          'You\'ll stop seeing their posts in your feed.',
          style: AppTextStyles.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Unfollow',
                style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (ok == true) {
      final success =
          await ref.read(isFollowingProvider(user.id).notifier).toggle();
      if (!success && context.mounted) {
        Helpers.snack(context, 'Could not unfollow @${user.username}.',
            isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(isFollowingProvider(user.id));
    final notifier = ref.read(isFollowingProvider(user.id).notifier);

    final follow = state.isFollowing
        ? _OutlinedAction(
            label: 'Following ✓',
            busy: state.busy,
            onTap: () => _confirmUnfollow(context, ref),
          )
        : _GradientAction(
            label: 'Follow',
            busy: state.busy,
            onTap: () async {
              final ok = await notifier.toggle();
              if (!ok && context.mounted) {
                Helpers.snack(context, 'Could not follow @${user.username}.',
                    isError: true);
              }
            },
          );

    return Row(
      children: [
        Expanded(child: follow),
        const SizedBox(width: 10),
        Expanded(
          child: _OutlinedAction(
            label: 'Message',
            busy: false,
            onTap: () => _openChat(context, ref),
          ),
        ),
      ],
    );
  }
}

class _GradientAction extends StatelessWidget {
  final String label;
  final bool busy;
  final VoidCallback onTap;
  const _GradientAction({
    required this.label,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 38,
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
                  : Text(
                      label,
                      style:
                          AppTextStyles.button.copyWith(color: AppColors.white),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OutlinedAction extends StatelessWidget {
  final String label;
  final bool busy;
  final VoidCallback onTap;
  const _OutlinedAction({
    required this.label,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 38,
      child: OutlinedButton(
        onPressed: busy ? null : onTap,
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: AppColors.border),
          shape: const RoundedRectangleBorder(
            borderRadius: AppRadii.medium,
          ),
          foregroundColor: AppColors.onSurface,
        ),
        child: Text(label,
            style:
                AppTextStyles.titleMedium.copyWith(color: AppColors.onSurface)),
      ),
    );
  }
}

class _PrivateLockState extends StatelessWidget {
  const _PrivateLockState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(AppIcons.lock_outline_rounded,
                color: AppColors.muted, size: 56),
            const SizedBox(height: 16),
            Text('🔒 This account is private', style: AppTextStyles.bodyLarge),
            const SizedBox(height: 8),
            Text(
              'Follow to see their posts and challenges.',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMedium,
            ),
          ],
        ),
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
        ],
      ),
    );
  }

  @override
  bool shouldRebuild(covariant SliverPersistentHeaderDelegate _) => false;
}
