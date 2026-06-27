import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/supabase/supabase_client.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/user_model.dart';
import '../../../../shared/widgets/avatar_widget.dart';
import '../providers/profile_provider.dart';

class UserFollowTile extends ConsumerWidget {
  final UserModel user;
  const UserFollowTile({super.key, required this.user});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isMe = user.id == SupabaseService.currentUserId;
    final state = ref.watch(isFollowingProvider(user.id));
    final notifier = ref.read(isFollowingProvider(user.id).notifier);

    return ListTile(
      onTap: () => context.push('/profile/${user.id}'),
      leading: AvatarWidget(
        avatarUrl: user.avatarUrl,
        fallbackText: user.username,
        size: 42,
      ),
      title: Text('@${user.username}', style: AppTextStyles.titleMedium),
      subtitle: user.displayName == null || user.displayName!.isEmpty
          ? null
          : Text(user.displayName!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodySmall),
      trailing: isMe
          ? null
          : _FollowButton(
              isFollowing: state.isFollowing,
              busy: state.busy,
              onTap: () async {
                final wasFollowing = state.isFollowing;
                final ok = await notifier.toggle();
                if (!ok && context.mounted) {
                  Helpers.snack(
                    context,
                    'Could not ${wasFollowing ? 'unfollow' : 'follow'} '
                    '@${user.username}.',
                    isError: true,
                  );
                }
              },
            ),
    );
  }
}

class _FollowButton extends StatelessWidget {
  final bool isFollowing;
  final bool busy;
  final VoidCallback onTap;

  const _FollowButton({
    required this.isFollowing,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 100,
      height: 34,
      child: Material(
        color: AppColors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            color: isFollowing ? AppColors.transparent : AppColors.brandPrimary,
            borderRadius: AppRadii.pill,
            border:
                isFollowing ? Border.all(color: AppColors.borderDefault) : null,
          ),
          child: InkWell(
            onTap: busy ? null : onTap,
            borderRadius: AppRadii.pill,
            child: Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: busy
                    ? SizedBox(
                        key: ValueKey('busy-$isFollowing'),
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            isFollowing
                                ? AppColors.textPrimary
                                : AppColors.white,
                          ),
                        ),
                      )
                    : Text(
                        isFollowing ? 'Following' : 'Follow',
                        key: ValueKey(isFollowing),
                        style: AppTextStyles.labelMedium.copyWith(
                          color: isFollowing
                              ? AppColors.textPrimary
                              : AppColors.white,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
