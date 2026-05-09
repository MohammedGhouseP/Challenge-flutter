import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_text_styles.dart';

/// Placeholder — replaced in Part 4.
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
            child: const Icon(Icons.add_rounded, size: 56, color: Colors.white),
          ),
          const SizedBox(height: 16),
          Text('Create', style: AppTextStyles.headingMedium),
          const SizedBox(height: 8),
          Text('Coming in Part 4', style: AppTextStyles.bodySmall),
        ],
      ),
    );
  }
}
