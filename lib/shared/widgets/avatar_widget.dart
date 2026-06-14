import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

class AvatarWidget extends StatelessWidget {
  final String? avatarUrl;
  final String? fallbackText;
  final double size;
  final bool showRing;

  const AvatarWidget({
    super.key,
    this.avatarUrl,
    this.fallbackText,
    this.size = 40,
    this.showRing = false,
  });

  @override
  Widget build(BuildContext context) {
    final inner = ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: avatarUrl != null && avatarUrl!.isNotEmpty
            ? CachedNetworkImage(
                imageUrl: avatarUrl!,
                fit: BoxFit.cover,
                placeholder: (_, __) => _fallback(),
                errorWidget: (_, __, ___) => _fallback(),
              )
            : _fallback(),
      ),
    );

    if (!showRing) return inner;

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: AppColors.primaryGradient,
      ),
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.backgroundPrimary,
        ),
        child: inner,
      ),
    );
  }

  Widget _fallback() {
    final initial = (fallbackText ?? '?').trim();
    final letter = initial.isEmpty ? '?' : initial[0].toUpperCase();
    return Container(
      decoration: const BoxDecoration(
        gradient: AppColors.primaryGradient,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Padding(
        padding: EdgeInsets.all(size * 0.26),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            letter,
            style: AppTextStyles.titleLarge.copyWith(
              color: AppColors.white,
            ),
          ),
        ),
      ),
    );
  }
}
