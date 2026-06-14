import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_text_styles.dart';
import 'presentation/widgets/create_type_sheet.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

/// Root of the "Create" tab. In normal use the bottom nav intercepts the
/// center tab and opens [CreateTypeSheet] directly (see MainShell._onTap),
/// so this screen is only reached by a direct deep-link to /create. It acts
/// as a functional fallback that opens the same creation picker.
class CreateScreen extends StatelessWidget {
  const CreateScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: const BoxDecoration(
              gradient: AppColors.primaryGradient,
              shape: BoxShape.circle,
            ),
            child: const Icon(AppIcons.add_rounded,
                size: 56, color: AppColors.white),
          ),
          const SizedBox(height: 16),
          Text('Create', style: AppTextStyles.headingMedium),
          const SizedBox(height: 8),
          Text(
            'Share a post or start a challenge.',
            style: AppTextStyles.bodySmall,
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => CreateTypeSheet.show(context),
            icon: const Icon(AppIcons.add_rounded),
            label: const Text('Get started'),
          ),
        ],
      ),
    );
  }
}
