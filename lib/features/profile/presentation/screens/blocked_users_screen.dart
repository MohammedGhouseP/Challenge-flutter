import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/widgets/avatar_widget.dart';
import '../providers/profile_provider.dart';

class BlockedUsersScreen extends ConsumerWidget {
  const BlockedUsersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(blockedUsersProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text('Blocked Users', style: AppTextStyles.headingSmall),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (users) {
          if (users.isEmpty) {
            return Center(
              child: Text(
                'You haven\'t blocked anyone',
                style: AppTextStyles.bodyMedium,
              ),
            );
          }
          return ListView.separated(
            itemCount: users.length,
            separatorBuilder: (_, __) =>
                const Divider(height: 1, color: AppColors.divider),
            itemBuilder: (_, index) {
              final user = users[index];
              return ListTile(
                leading: AvatarWidget(
                  avatarUrl: user.avatarUrl,
                  fallbackText: user.username,
                  size: 42,
                ),
                title:
                    Text('@${user.username}', style: AppTextStyles.bodyLarge),
                trailing: TextButton(
                  onPressed: () async {
                    try {
                      await ref
                          .read(profileRepositoryProvider)
                          .unblockUser(user.id);
                      ref.invalidate(blockedUsersProvider);
                    } catch (e, stackTrace) {
                      Helpers.reportError(e, stackTrace);
                      if (context.mounted) {
                        Helpers.snack(context, '$e', isError: true);
                      }
                    }
                  },
                  child: Text('Unblock', style: AppTextStyles.link),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
