import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_text_styles.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/avatar_widget.dart';
import '../auth/presentation/providers/auth_provider.dart';

/// Placeholder — replaced in Part 6.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(currentProfileProvider);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          profileAsync.when(
            data: (profile) => Column(
              children: [
                AvatarWidget(
                  avatarUrl: profile?.avatarUrl,
                  fallbackText: profile?.username,
                  size: 96,
                  showRing: true,
                ),
                const SizedBox(height: 16),
                Text(
                  profile?.displayName ?? profile?.username ?? 'Guest',
                  style: AppTextStyles.headingMedium,
                ),
                const SizedBox(height: 4),
                Text('@${profile?.username ?? '...'}',
                    style: AppTextStyles.bodyMedium),
              ],
            ),
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
            error: (_, __) =>
                Text('Could not load profile', style: AppTextStyles.bodyMedium),
          ),
          const SizedBox(height: 32),
          Text('Coming in Part 6', style: AppTextStyles.bodySmall),
          const SizedBox(height: 32),
          AppButton(
            label: 'Log out',
            variant: AppButtonVariant.outline,
            onPressed: () async {
              await ref.read(authControllerProvider.notifier).signOut();
              if (context.mounted) context.go('/login');
            },
          ),
        ],
      ),
    );
  }
}
