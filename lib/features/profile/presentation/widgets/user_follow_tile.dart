import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/supabase/supabase_client.dart';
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
              onTap: notifier.toggle,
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
    final spinner = busy
        ? const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          )
        : null;

    if (isFollowing) {
      return SizedBox(
        width: 96,
        height: 34,
        child: OutlinedButton(
          onPressed: busy ? null : onTap,
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: AppColors.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            foregroundColor: AppColors.onSurface,
            padding: EdgeInsets.zero,
          ),
          child: spinner ??
              Text('Following',
                  style: AppTextStyles.caption
                      .copyWith(color: AppColors.onSurface)),
        ),
      );
    }
    return SizedBox(
      width: 96,
      height: 34,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: busy ? null : onTap,
          borderRadius: BorderRadius.circular(10),
          child: Ink(
            decoration: BoxDecoration(
              gradient: AppColors.primaryGradient,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: spinner ??
                  Text('Follow',
                      style:
                          AppTextStyles.caption.copyWith(color: Colors.white)),
            ),
          ),
        ),
      ),
    );
  }
}
