import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

import '../core/constants/app_constants.dart';
import '../core/theme/app_theme.dart';
import '../core/notifications/notification_router.dart';
import '../features/chat/presentation/providers/chat_provider.dart';
import '../features/create/presentation/widgets/create_type_sheet.dart';
import '../features/profile/presentation/providers/profile_provider.dart';
import '../features/profile/presentation/widgets/notification_banner.dart';
import '../shared/models/notification_model.dart';
import '../shared/widgets/gradient_text.dart';

class MainShell extends ConsumerWidget {
  final StatefulNavigationShell navigationShell;
  const MainShell({super.key, required this.navigationShell});

  static const _items = <_NavItem>[
    _NavItem(
      icon: AppIcons.home_outlined,
      activeIcon: AppIcons.home_rounded,
      label: 'Home',
    ),
    _NavItem(
      icon: AppIcons.explore_outlined,
      activeIcon: AppIcons.explore,
      label: 'Explore',
    ),
    _NavItem(
      icon: AppIcons.add_circle_outline,
      activeIcon: AppIcons.add_circle,
      label: 'Create',
      isCreate: true,
    ),
    _NavItem(
      icon: AppIcons.chat_bubble_outline,
      activeIcon: AppIcons.chat_bubble,
      label: 'Chat',
    ),
    _NavItem(
      icon: AppIcons.person_outline,
      activeIcon: AppIcons.person,
      label: 'Profile',
    ),
  ];

  void _onTap(BuildContext context, int index) {
    // Center tab: show creation picker instead of switching tabs.
    if (index == 2) {
      CreateTypeSheet.show(context);
      return;
    }
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  void _onNewNotification(BuildContext context, NotificationModel n) {
    NotificationBanner.show(
      context,
      notification: n,
      onTap: () {
        if (context.mounted) context.push(routeForNotificationModel(n));
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentIndex = navigationShell.currentIndex;
    final chatUnread = ref.watch(unreadCountProvider).valueOrNull ?? 0;
    final notifUnread =
        ref.watch(unreadNotificationCountProvider).valueOrNull ?? 0;
    final totalBell = chatUnread + notifUnread;

    // Slide in the top banner whenever a new notification lands.
    ref.listen(notificationBannerStreamProvider, (prev, next) {
      next.whenData((n) => _onNewNotification(context, n));
    });

    // Home owns its own SliverAppBar; other tabs use the shell's app bar.
    final showShellAppBar = currentIndex != 0;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: showShellAppBar
          ? _ShellAppBar(currentIndex: currentIndex, unreadCount: totalBell)
          : null,
      body: navigationShell,
      bottomNavigationBar: _BottomNav(
        items: _items,
        currentIndex: currentIndex,
        unreadCount: chatUnread,
        onTap: (i) => _onTap(context, i),
      ),
    );
  }
}

class _ShellAppBar extends StatelessWidget implements PreferredSizeWidget {
  final int currentIndex;
  final int unreadCount;
  const _ShellAppBar({
    required this.currentIndex,
    required this.unreadCount,
  });

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    final title = MainShell._items[currentIndex].label;

    return AppBar(
      backgroundColor: AppColors.background,
      elevation: 0,
      titleSpacing: 20,
      title: currentIndex == 0
          ? GradientText(
              AppConstants.appName,
              style: AppTextStyles.headingMedium,
            )
          : Text(title, style: AppTextStyles.headingSmall),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: _NotificationBell(
            unreadCount: unreadCount,
            onTap: () => context.push('/notifications'),
          ),
        ),
      ],
    );
  }
}

class _NotificationBell extends StatelessWidget {
  final int unreadCount;
  final VoidCallback onTap;

  const _NotificationBell({required this.unreadCount, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          const Icon(
            AppIcons.notifications_none_rounded,
            color: AppColors.textPrimary,
            size: AppIconSizes.md,
          ),
          if (unreadCount > 0)
            Positioned(
              right: -2,
              top: -2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                decoration: BoxDecoration(
                  color: AppColors.error,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.background, width: 1.5),
                ),
                alignment: Alignment.center,
                child: Text(
                  unreadCount > 99 ? '99+' : '$unreadCount',
                  style: AppTextStyles.labelSmall.copyWith(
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

class _NavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool isCreate;
  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.isCreate = false,
  });
}

class _BottomNav extends StatelessWidget {
  final List<_NavItem> items;
  final int currentIndex;
  final int unreadCount;
  final ValueChanged<int> onTap;

  const _BottomNav({
    required this.items,
    required this.currentIndex,
    required this.unreadCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.backgroundPrimary,
        border: Border(
          top: BorderSide(color: AppColors.borderSubtle, width: 0.5),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 56,
          child: Row(
            children: List.generate(items.length, (i) {
              final item = items[i];
              final badge = i == 3 ? unreadCount : 0;
              return _NavTab(
                item: item,
                active: currentIndex == i,
                badgeCount: badge,
                onTap: () => onTap(i),
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _NavTab extends StatelessWidget {
  final _NavItem item;
  final bool active;
  final int badgeCount;
  final VoidCallback onTap;

  const _NavTab({
    required this.item,
    required this.active,
    required this.onTap,
    this.badgeCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.brandPrimary : AppColors.textTertiary;

    Widget iconWidget;
    if (item.isCreate) {
      iconWidget = AnimatedScale(
        scale: active ? 1.04 : 1,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            gradient: AppColors.primaryGradient,
            shape: BoxShape.circle,
            boxShadow: AppShadows.glow,
          ),
          child: const Icon(
            AppIcons.add_rounded,
            color: AppColors.white,
            size: AppIconSizes.navCreate,
          ),
        ),
      );
    } else {
      final baseIcon = AnimatedScale(
        scale: active ? 1.08 : 1,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        child: Icon(
          active ? item.activeIcon : item.icon,
          color: color,
          size: active ? AppIconSizes.navActive : AppIconSizes.navInactive,
        ),
      );
      iconWidget = Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          baseIcon,
          if (badgeCount > 0)
            Positioned(
              right: -10,
              top: -8,
              child: _NavBadge(count: badgeCount),
            ),
        ],
      );
    }

    return Expanded(
      child: Tooltip(
        message: item.label,
        child: InkResponse(
          onTap: onTap,
          radius: 28,
          containedInkWell: false,
          child: Center(
            child: Semantics(
              label: item.label,
              button: true,
              selected: active,
              child: iconWidget,
            ),
          ),
        ),
      ),
    );
  }
}

class _NavBadge extends StatelessWidget {
  final int count;

  const _NavBadge({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: AppColors.accentRed,
        borderRadius: AppRadii.pill,
        border: Border.all(color: AppColors.backgroundPrimary, width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(
        count > 9 ? '9+' : '$count',
        style: AppTextStyles.labelSmall.copyWith(
          color: AppColors.white,
        ),
      ),
    );
  }
}
