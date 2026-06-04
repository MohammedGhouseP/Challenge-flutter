import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_text_styles.dart';
import '../../core/utils/validators.dart';

/// Animated bar + label that visualises [PasswordStrength] for the
/// currently-typed password. Hidden when the input is empty.
class PasswordStrengthIndicator extends StatelessWidget {
  final String password;
  const PasswordStrengthIndicator({super.key, required this.password});

  @override
  Widget build(BuildContext context) {
    if (password.isEmpty) return const SizedBox.shrink();
    final strength = Validators.passwordStrength(password);

    final fraction = switch (strength) {
      PasswordStrength.weak       => 0.25,
      PasswordStrength.fair       => 0.5,
      PasswordStrength.strong     => 0.75,
      PasswordStrength.veryStrong => 1.0,
    };
    final color = switch (strength) {
      PasswordStrength.weak       => AppColors.error,
      PasswordStrength.fair       => Colors.orange,
      PasswordStrength.strong     => Colors.lightGreen,
      PasswordStrength.veryStrong => Colors.green,
    };
    final label = switch (strength) {
      PasswordStrength.weak       => 'Weak',
      PasswordStrength.fair       => 'Fair',
      PasswordStrength.strong     => 'Strong',
      PasswordStrength.veryStrong => 'Very strong',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: fraction,
            minHeight: 4,
            backgroundColor: AppColors.surfaceVariant,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Password strength: $label',
          style: AppTextStyles.caption.copyWith(color: color),
        ),
      ],
    );
  }
}
