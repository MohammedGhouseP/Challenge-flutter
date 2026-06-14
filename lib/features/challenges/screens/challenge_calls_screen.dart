import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_text_styles.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../core/utils/helpers.dart';
import '../data/challenge_models.dart';
import '../providers/challenges_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class ChallengeCallsScreen extends ConsumerWidget {
  const ChallengeCallsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final calls = ref.watch(challengeCallsProvider);
    final uid = SupabaseService.currentUserId;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: const Text('Challenge calls'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Incoming'),
              Tab(text: 'Outgoing'),
            ],
          ),
        ),
        body: calls.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (items) => TabBarView(
            children: [
              _CallsList(
                items: items.where((item) => item.toUserId == uid).toList(),
                incoming: true,
              ),
              _CallsList(
                items: items.where((item) => item.fromUserId == uid).toList(),
                incoming: false,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CallsList extends ConsumerWidget {
  final List<ChallengeCallModel> items;
  final bool incoming;

  const _CallsList({required this.items, required this.incoming});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (items.isEmpty) return const Center(child: Text('No challenge calls.'));
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(challengeCallsProvider),
      child: ListView.separated(
        itemCount: items.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (_, index) {
          final item = items[index];
          final username =
              incoming ? item.fromUser?.username : item.toUser?.username;
          final canRespond =
              incoming && item.status == ChallengeCallStatus.pending;
          return ListTile(
            onTap: () => context.push('/challenges/${item.challengeId}'),
            title: Text(
              item.challenge?.title ?? 'Challenge',
              style: AppTextStyles.titleMedium,
            ),
            subtitle: Text(
              '${incoming ? 'From' : 'To'} @${username ?? 'unknown'}'
              '${item.message == null ? '' : '\n${item.message}'}',
              style: AppTextStyles.bodySmall,
            ),
            trailing: canRespond
                ? Wrap(
                    spacing: 4,
                    children: [
                      IconButton(
                        tooltip: 'Accept',
                        onPressed: () => _respond(context, ref, item, true),
                        icon: const Icon(AppIcons.check_circle_outline,
                            color: AppColors.success),
                      ),
                      IconButton(
                        tooltip: 'Decline',
                        onPressed: () => _respond(context, ref, item, false),
                        icon: const Icon(AppIcons.cancel_outlined,
                            color: AppColors.error),
                      ),
                    ],
                  )
                : Text(item.status.name, style: AppTextStyles.caption),
          );
        },
      ),
    );
  }

  Future<void> _respond(
    BuildContext context,
    WidgetRef ref,
    ChallengeCallModel call,
    bool accept,
  ) async {
    try {
      await ref.read(challengesRepositoryProvider).respondToCall(
            call,
            accept
                ? ChallengeCallStatus.accepted
                : ChallengeCallStatus.declined,
          );
      ref.invalidate(challengeCallsProvider);
      ref.invalidate(challengeParticipantsProvider(call.challengeId));
      ref.invalidate(myChallengeParticipantProvider(call.challengeId));
      if (context.mounted) Helpers.snack(context, 'Challenge call updated.');
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (context.mounted) Helpers.snack(context, '$e', isError: true);
    }
  }
}
