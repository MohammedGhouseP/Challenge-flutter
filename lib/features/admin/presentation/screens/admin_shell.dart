import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:timeago/timeago.dart' as timeago;

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/challenge_model.dart';
import '../../../../shared/models/user_model.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../providers/admin_provider.dart';
import '../providers/reports_provider.dart';
import 'reports_list_screen.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

/// Top-level admin app. Only reachable when `currentProfile.isAdmin`.
/// Five tabs: Users / Challenges / Blocked Keywords / Logs / Reports.
class AdminShell extends StatelessWidget {
  const AdminShell({super.key});

  @override
  Widget build(BuildContext context) {
    return const AdminAccessGate(child: _AdminPanel());
  }
}

class AdminAccessGate extends ConsumerWidget {
  final Widget child;

  const AdminAccessGate({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentProfileProvider);
    return profile.when(
      loading: () => const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (_, __) => const _AdminAccessDenied(),
      data: (value) =>
          value?.isAdmin == true ? child : const _AdminAccessDenied(),
    );
  }
}

class _AdminAccessDenied extends StatelessWidget {
  const _AdminAccessDenied();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(AppIcons.lock_outline_rounded, size: 44),
            const SizedBox(height: 12),
            Text('Admin access required', style: AppTextStyles.headingSmall),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => context.go('/home'),
              child: const Text('Back to home'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AdminPanel extends ConsumerWidget {
  const _AdminPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(reportsRealtimeProvider);
    final pendingReports = ref.watch(pendingReportsCountProvider);

    return DefaultTabController(
      length: 5,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.background,
          title: Text('Admin', style: AppTextStyles.headingSmall),
          actions: [
            IconButton(
              icon: const Icon(AppIcons.logout_rounded, color: AppColors.error),
              tooltip: 'Sign out',
              onPressed: () async {
                await ref.read(authControllerProvider.notifier).signOut();
                clearUserScopedCaches(ref);
                if (context.mounted) context.go('/login');
              },
            ),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabs: [
              const Tab(text: 'Users'),
              const Tab(text: 'Challenges'),
              const Tab(text: 'Keywords'),
              const Tab(text: 'Logs'),
              Tab(
                child: _ReportsTabLabel(
                  count: pendingReports.valueOrNull ?? 0,
                ),
              ),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _UsersTab(),
            _ChallengesTab(),
            _KeywordsTab(),
            _LogsTab(),
            ReportsListScreen(),
          ],
        ),
      ),
    );
  }
}

// =====================================================================
// Users
// =====================================================================

const bool kExportEnabled = false;

class _UsersTab extends ConsumerStatefulWidget {
  const _UsersTab();

  @override
  ConsumerState<_UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends ConsumerState<_UsersTab> {
  late final ScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController()..addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.extentAfter < 240) {
      ref.read(adminUsersProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(adminUsersProvider);
    final bannedOnly = ref.watch(adminBannedOnlyProvider);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'Search by username or display name',
              prefixIcon: Icon(AppIcons.search),
            ),
            onChanged: (v) =>
                ref.read(adminUserQueryProvider.notifier).state = v.trim(),
          ),
        ),
        SwitchListTile(
          value: bannedOnly,
          onChanged: (v) =>
              ref.read(adminBannedOnlyProvider.notifier).state = v,
          title: Text('Banned only', style: AppTextStyles.bodyMedium),
          activeThumbColor: AppColors.primary,
          dense: true,
        ),
        if (kExportEnabled)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: null,
                icon: const Icon(AppIcons.download_rounded),
                label: const Text('Export'),
              ),
            ),
          ),
        const Divider(height: 1),
        Expanded(child: _buildList(state)),
      ],
    );
  }

  Widget _buildList(AdminUsersState state) {
    if (state.isLoading && state.users.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.error != null && state.users.isEmpty) {
      return Center(child: Text('Error: ${state.error}'));
    }
    if (state.users.isEmpty) {
      return const Center(child: Text('No users.'));
    }

    return RefreshIndicator(
      onRefresh: ref.read(adminUsersProvider.notifier).refresh,
      child: ListView.separated(
        controller: _scrollController,
        itemCount: state.users.length + (state.isLoading ? 1 : 0),
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (_, i) {
          if (i == state.users.length) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          return _UserTile(user: state.users[i]);
        },
      ),
    );
  }
}

class _UserTile extends ConsumerWidget {
  final UserModel user;
  const _UserTile({required this.user});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: AppColors.surfaceVariant,
        backgroundImage:
            user.avatarUrl != null ? NetworkImage(user.avatarUrl!) : null,
        child: user.avatarUrl == null
            ? Text(
                user.username.isNotEmpty ? user.username[0].toUpperCase() : '?')
            : null,
      ),
      title: Row(
        children: [
          Expanded(
            child: Text('@${user.username}', style: AppTextStyles.bodyLarge),
          ),
          if (user.isAdmin)
            const _Badge(text: 'admin', color: AppColors.accentGold),
          if (user.isBanned) ...[
            const SizedBox(width: 4),
            const _Badge(text: 'banned', color: AppColors.error),
          ],
        ],
      ),
      subtitle: Text(
        user.bannedReason ?? (user.displayName ?? '—'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.caption,
      ),
      trailing: user.isAdmin
          ? null
          : (user.isBanned
              ? TextButton(
                  onPressed: () => _confirm(
                    context,
                    ref,
                    title: 'Unban @${user.username}?',
                    action: () =>
                        ref.read(adminRepositoryProvider).unbanUser(user.id),
                  ),
                  child: const Text('Unban'),
                )
              : TextButton(
                  onPressed: () => _banDialog(context, ref),
                  child: const Text('Ban',
                      style: TextStyle(color: AppColors.error)),
                )),
    );
  }

  Future<void> _banDialog(BuildContext context, WidgetRef ref) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        title:
            Text('Ban @${user.username}?', style: AppTextStyles.headingSmall),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(hintText: 'Reason (optional)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ban', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await _confirm(
      context,
      ref,
      title: 'Banning…',
      action: () => ref.read(adminRepositoryProvider).banUser(user.id,
          reason: ctrl.text.trim().isEmpty ? null : ctrl.text.trim()),
    );
  }

  Future<void> _confirm(
    BuildContext context,
    WidgetRef ref, {
    required String title,
    required Future<void> Function() action,
  }) async {
    try {
      await action();
      ref.invalidate(adminUsersProvider);
      ref.invalidate(adminLogsProvider);
      if (context.mounted) Helpers.snack(context, 'Done.');
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (context.mounted) Helpers.snack(context, e.toString(), isError: true);
    }
  }
}

// =====================================================================
// Challenges
// =====================================================================

class _ChallengesTab extends ConsumerWidget {
  const _ChallengesTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final challenges = ref.watch(adminChallengesProvider);
    return challenges.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (list) {
        if (list.isEmpty) {
          return const Center(child: Text('No challenges.'));
        }
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(adminChallengesProvider),
          child: ListView.separated(
            itemCount: list.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) => _ChallengeTile(challenge: list[i]),
          ),
        );
      },
    );
  }
}

class _ChallengeTile extends ConsumerWidget {
  final ChallengeModel challenge;
  const _ChallengeTile({required this.challenge});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListTile(
      leading: const Icon(AppIcons.tag_rounded),
      title: Row(
        children: [
          Expanded(
            child:
                Text('#${challenge.keyword}', style: AppTextStyles.bodyLarge),
          ),
          if (challenge.isStopped)
            const _Badge(text: 'stopped', color: AppColors.error),
        ],
      ),
      subtitle: Text(
        '${challenge.participantCount} participants · ${challenge.stage.name}',
        style: AppTextStyles.caption,
      ),
      trailing: challenge.isStopped
          ? TextButton(
              onPressed: () => _run(
                context,
                ref,
                action: () => ref
                    .read(adminRepositoryProvider)
                    .unstopChallenge(challenge.id),
              ),
              child: const Text('Resume'),
            )
          : TextButton(
              onPressed: () => _stopDialog(context, ref),
              child:
                  const Text('Stop', style: TextStyle(color: AppColors.error)),
            ),
    );
  }

  Future<void> _stopDialog(BuildContext context, WidgetRef ref) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Stop #${challenge.keyword}?',
            style: AppTextStyles.headingSmall),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(hintText: 'Reason (optional)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Stop', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await _run(
      context,
      ref,
      action: () => ref.read(adminRepositoryProvider).stopChallenge(
            challenge.id,
            reason: ctrl.text.trim().isEmpty ? null : ctrl.text.trim(),
          ),
    );
  }

  Future<void> _run(
    BuildContext context,
    WidgetRef ref, {
    required Future<void> Function() action,
  }) async {
    try {
      await action();
      ref.invalidate(adminChallengesProvider);
      ref.invalidate(adminLogsProvider);
      if (context.mounted) Helpers.snack(context, 'Done.');
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (context.mounted) Helpers.snack(context, e.toString(), isError: true);
    }
  }
}

// =====================================================================
// Blocked keywords
// =====================================================================

class _KeywordsTab extends ConsumerWidget {
  const _KeywordsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(adminBlockedKeywordsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        icon: const Icon(AppIcons.block_rounded),
        label: const Text('Block keyword'),
        onPressed: () => _addDialog(context, ref),
      ),
      body: list.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (kws) {
          if (kws.isEmpty) {
            return const Center(child: Text('No blocked keywords.'));
          }
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(adminBlockedKeywordsProvider),
            child: ListView.separated(
              itemCount: kws.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final k = kws[i];
                return ListTile(
                  leading: const Icon(AppIcons.block_rounded,
                      color: AppColors.error),
                  title: Text('#${k.keyword}', style: AppTextStyles.bodyLarge),
                  subtitle: Text(k.reason ?? '—', style: AppTextStyles.caption),
                  trailing: TextButton(
                    onPressed: () async {
                      try {
                        await ref
                            .read(adminRepositoryProvider)
                            .unblockKeyword(k.keyword);
                        ref.invalidate(adminBlockedKeywordsProvider);
                        ref.invalidate(adminLogsProvider);
                        if (context.mounted) {
                          Helpers.snack(context, 'Unblocked.');
                        }
                      } catch (e, stackTrace) {
                        Helpers.reportError(e, stackTrace);
                        if (context.mounted) {
                          Helpers.snack(context, e.toString(), isError: true);
                        }
                      }
                    },
                    child: const Text('Unblock'),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Future<void> _addDialog(BuildContext context, WidgetRef ref) async {
    final kw = TextEditingController();
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Block a keyword', style: AppTextStyles.headingSmall),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: kw,
              decoration: const InputDecoration(hintText: 'keyword (no #)'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: reason,
              decoration: const InputDecoration(hintText: 'Reason (optional)'),
            ),
          ],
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
    if (ok != true) return;
    try {
      await ref.read(adminRepositoryProvider).blockKeyword(
            kw.text,
            reason: reason.text.trim().isEmpty ? null : reason.text.trim(),
          );
      ref.invalidate(adminBlockedKeywordsProvider);
      ref.invalidate(adminLogsProvider);
      if (context.mounted) Helpers.snack(context, 'Keyword blocked.');
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (context.mounted) Helpers.snack(context, e.toString(), isError: true);
    }
  }
}

// =====================================================================
// Logs
// =====================================================================

class _LogsTab extends ConsumerWidget {
  const _LogsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logs = ref.watch(adminLogsProvider);
    return logs.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (list) {
        if (list.isEmpty) {
          return const Center(child: Text('No admin actions yet.'));
        }
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(adminLogsProvider),
          child: ListView.separated(
            itemCount: list.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final l = list[i];
              return ListTile(
                leading: const Icon(AppIcons.history_rounded),
                title: Text(
                  '${l.action} · ${l.targetType ?? '—'}',
                  style: AppTextStyles.bodyMedium,
                ),
                subtitle: Text(
                  '${l.targetId ?? ''}'
                  '${l.reason != null ? '  ·  ${l.reason}' : ''}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption,
                ),
                trailing: Text(
                  timeago.format(l.createdAt, locale: 'en_short'),
                  style: AppTextStyles.caption,
                ),
              );
            },
          ),
        );
      },
    );
  }
}

// =====================================================================
// Shared
// =====================================================================

class _Badge extends StatelessWidget {
  final String text;
  final Color color;
  const _Badge({required this.text, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color, width: 0.5),
        ),
        child: Text(text, style: AppTextStyles.caption.copyWith(color: color)),
      );
}

class _ReportsTabLabel extends StatelessWidget {
  final int count;

  const _ReportsTabLabel({required this.count});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('Reports'),
        if (count > 0) ...[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: AppColors.error,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              count.toString(),
              style: AppTextStyles.caption.copyWith(color: AppColors.white),
            ),
          ),
        ],
      ],
    );
  }
}
