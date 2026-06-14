import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/user_model.dart';
import '../../../../shared/widgets/avatar_widget.dart';
import '../providers/profile_provider.dart';

class SuggestedUsersRow extends ConsumerWidget {
  final EdgeInsetsGeometry padding;
  final String title;

  const SuggestedUsersRow({
    super.key,
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 8),
    this.title = 'People to follow',
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(suggestedUsersProvider);
    if (state.isLoading && state.users.isEmpty) {
      return SizedBox(
        height: 132,
        child: ListView.separated(
          padding: padding,
          scrollDirection: Axis.horizontal,
          itemCount: 4,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, __) => Container(
            width: 124,
            decoration: BoxDecoration(
              color: AppColors.surfaceVariant,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      );
    }
    if (state.users.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: 156,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsetsDirectional.only(
              start: padding.horizontal / 2,
              top: 8,
              bottom: 8,
            ),
            child: Text(title, style: AppTextStyles.titleMedium),
          ),
          Expanded(
            child: ListView.separated(
              padding: EdgeInsetsDirectional.only(
                start: padding.horizontal / 2,
                end: padding.horizontal / 2,
              ),
              scrollDirection: Axis.horizontal,
              itemCount: state.users.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, index) => _SuggestedUserCard(
                user: state.users[index],
                onFollow: () => ref
                    .read(suggestedUsersProvider.notifier)
                    .follow(state.users[index]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SuggestedUserCard extends StatelessWidget {
  final UserModel user;
  final VoidCallback onFollow;

  const _SuggestedUserCard({
    required this.user,
    required this.onFollow,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => context.push('/profile/${user.id}'),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 128,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            AvatarWidget(
              avatarUrl: user.avatarUrl,
              fallbackText: user.username,
              size: 42,
            ),
            const SizedBox(height: 6),
            Text(
              '@${user.username}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.titleMedium,
            ),
            const SizedBox(height: 2),
            Text(
              '${Helpers.formatCount(user.followersCount)} followers',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption,
            ),
            const Spacer(),
            SizedBox(
              height: 30,
              width: double.infinity,
              child: FilledButton(
                onPressed: onFollow,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text('Follow'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
