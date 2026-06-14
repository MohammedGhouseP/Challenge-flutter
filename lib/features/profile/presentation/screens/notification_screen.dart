import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shimmer/shimmer.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../shared/models/notification_model.dart';
import '../providers/profile_provider.dart';
import '../widgets/notification_tile.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class NotificationScreen extends ConsumerStatefulWidget {
  const NotificationScreen({super.key});

  @override
  ConsumerState<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends ConsumerState<NotificationScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(notificationsProvider.notifier).markAllRead();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notificationsProvider);
    final notifs = state.notifications;
    final unread = notifs.where((n) => !n.isRead).toList();
    final read = notifs.where((n) => n.isRead).toList();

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
        title: Text('Notifications', style: AppTextStyles.headingSmall),
        actions: [
          TextButton(
            onPressed: notifs.where((n) => !n.isRead).isEmpty
                ? null
                : () => ref.read(notificationsProvider.notifier).markAllRead(),
            child: Text(
              'Mark all read',
              style: AppTextStyles.link.copyWith(
                color: notifs.where((n) => !n.isRead).isEmpty
                    ? AppColors.muted
                    : AppColors.primary,
              ),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        backgroundColor: AppColors.surface,
        onRefresh: () => ref.read(notificationsProvider.notifier).refresh(),
        child: _buildBody(state, unread, read),
      ),
    );
  }

  Widget _buildBody(
    NotificationsState state,
    List<NotificationModel> unread,
    List<NotificationModel> read,
  ) {
    if (state.isLoading && state.notifications.isEmpty) {
      return const _LoadingShimmer();
    }
    if (state.notifications.isEmpty) {
      return const _EmptyState();
    }
    return ListView(
      children: [
        if (unread.isNotEmpty) ...[
          const _SectionHeader('New'),
          ...unread.map((n) => NotificationTile(
                notification: n,
                post: n.postId == null ? null : state.postsById[n.postId!],
              )),
        ],
        if (read.isNotEmpty) ...[
          const _SectionHeader('Earlier'),
          ...read.map((n) => NotificationTile(
                notification: n,
                post: n.postId == null ? null : state.postsById[n.postId!],
              )),
        ],
        const SizedBox(height: 24),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String text;
  const _SectionHeader(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      child: Text(
        text,
        style: AppTextStyles.titleMedium.copyWith(color: AppColors.muted),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      children: [
        const SizedBox(height: 48),
        const Icon(AppIcons.notifications_none_rounded,
            color: AppColors.muted, size: 72),
        const SizedBox(height: 16),
        Text(
          'No notifications yet 🔔',
          textAlign: TextAlign.center,
          style: AppTextStyles.headingSmall,
        ),
        const SizedBox(height: 6),
        Text(
          'When someone likes or comments on your posts, you\'ll see it here.',
          textAlign: TextAlign.center,
          style: AppTextStyles.bodyMedium,
        ),
      ],
    );
  }
}

class _LoadingShimmer extends StatelessWidget {
  const _LoadingShimmer();

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: AppColors.surfaceVariant,
      highlightColor: AppColors.backgroundTertiary,
      child: ListView.builder(
        itemCount: 8,
        itemBuilder: (_, i) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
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
                      width: 160,
                      height: 12,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: 80,
                      height: 10,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.surfaceVariant,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
