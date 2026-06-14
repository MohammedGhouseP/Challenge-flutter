import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';

class InsightsScreen extends StatelessWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        title: Text('Insights', style: AppTextStyles.headingSmall),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Text(
            'Full insights coming soon',
            textAlign: TextAlign.center,
            style: AppTextStyles.bodyLarge.copyWith(color: AppColors.muted),
          ),
        ),
      ),
    );
  }
}
