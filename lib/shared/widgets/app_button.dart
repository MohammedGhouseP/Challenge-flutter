import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

enum AppButtonVariant { primary, secondary, outline, ghost }

class AppButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final AppButtonVariant variant;
  final IconData? icon;
  final double? width;

  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.variant = AppButtonVariant.primary,
    this.icon,
    this.width,
  });

  @override
  Widget build(BuildContext context) {
    final unavailable = onPressed == null;
    final disabled = unavailable || loading;

    final child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (loading)
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(AppColors.white),
            ),
          )
        else ...[
          if (icon != null) ...[
            Icon(icon, size: AppIconSizes.sm, color: _foreground(unavailable)),
            const SizedBox(width: AppSpacing.sm),
          ],
          Text(label,
              style: AppTextStyles.button.copyWith(
                color: _foreground(unavailable),
              )),
        ],
      ],
    );

    final inner = SizedBox(
      width: width ?? double.infinity,
      height: 48,
      child: Material(
        color: AppColors.transparent,
        child: InkWell(
          onTap: disabled ? null : onPressed,
          borderRadius: AppRadii.medium,
          child: Center(child: child),
        ),
      ),
    );

    final decoration = _decoration(unavailable);
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 120),
      opacity: disabled && !loading ? 0.9 : 1.0,
      child: DecoratedBox(decoration: decoration, child: inner),
    );
  }

  BoxDecoration _decoration(bool unavailable) {
    switch (variant) {
      case AppButtonVariant.primary:
        return BoxDecoration(
          color: unavailable ? AppColors.borderSubtle : AppColors.brandPrimary,
          borderRadius: AppRadii.medium,
          boxShadow: unavailable ? null : AppShadows.glow,
        );
      case AppButtonVariant.secondary:
        return const BoxDecoration(
          color: AppColors.surfaceElevated,
          borderRadius: AppRadii.medium,
        );
      case AppButtonVariant.outline:
        return BoxDecoration(
          border: Border.all(color: AppColors.borderDefault, width: 1),
          borderRadius: AppRadii.medium,
        );
      case AppButtonVariant.ghost:
        return const BoxDecoration(borderRadius: AppRadii.medium);
    }
  }

  Color _foreground(bool unavailable) {
    if (unavailable) return AppColors.textTertiary;
    switch (variant) {
      case AppButtonVariant.primary:
        return AppColors.white;
      case AppButtonVariant.secondary:
        return AppColors.textPrimary;
      case AppButtonVariant.outline:
      case AppButtonVariant.ghost:
        return AppColors.textSecondary;
    }
  }
}
