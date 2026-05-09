import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_text_styles.dart';

/// Placeholder — replaced in Part 3.
class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.explore_rounded,
              size: 64, color: AppColors.primary),
          const SizedBox(height: 16),
          Text('Explore', style: AppTextStyles.headingMedium),
          const SizedBox(height: 8),
          Text('Coming in Part 3', style: AppTextStyles.bodySmall),
        ],
      ),
    );
  }
}
