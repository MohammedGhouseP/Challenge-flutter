import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../shared/models/user_model.dart';
import '../../../../shared/widgets/avatar_widget.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class UserSearchTile extends StatelessWidget {
  final UserModel user;
  final VoidCallback onTap;
  final bool? selected;

  const UserSearchTile({
    super.key,
    required this.user,
    required this.onTap,
    this.selected,
  });

  @override
  Widget build(BuildContext context) {
    final showCheckbox = selected != null;
    return ListTile(
      onTap: onTap,
      leading: AvatarWidget(
        avatarUrl: user.avatarUrl,
        fallbackText: user.username,
        size: 44,
      ),
      title: Text('@${user.username}', style: AppTextStyles.titleMedium),
      subtitle: user.displayName == null || user.displayName!.isEmpty
          ? null
          : Text(user.displayName!, style: AppTextStyles.bodySmall),
      trailing: showCheckbox
          ? Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: selected! ? AppColors.primary : AppColors.transparent,
                border: Border.all(
                  color: selected! ? AppColors.primary : AppColors.border,
                  width: 1.5,
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: selected!
                  ? const Icon(AppIcons.check_rounded,
                      color: AppColors.white, size: 16)
                  : null,
            )
          : null,
    );
  }
}
