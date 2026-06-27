import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

import '../../../../core/constants/app_colors.dart';

class PostShimmer extends StatelessWidget {
  const PostShimmer({super.key});

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      // Highlight must be lighter than the base so the sweep reads as a glide
      // of light, not a dark smear.
      baseColor: AppColors.backgroundTertiary,
      highlightColor: AppColors.surfaceElevated,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _circle(38),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _box(width: 120, height: 12),
                      const SizedBox(height: 6),
                      _box(width: 80, height: 10),
                    ],
                  ),
                ),
                _box(width: 40, height: 10),
              ],
            ),
            const SizedBox(height: 12),
            AspectRatio(
              aspectRatio: 1,
              child: ClipRRect(
                borderRadius: AppRadii.large,
                child: Container(color: AppColors.surfaceVariant),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _box(width: 60, height: 24),
                const SizedBox(width: 12),
                _box(width: 60, height: 24),
                const SizedBox(width: 12),
                _box(width: 60, height: 24),
                const Spacer(),
                _box(width: 100, height: 24, radius: 12),
              ],
            ),
            const SizedBox(height: 12),
            _box(width: double.infinity, height: 12),
            const SizedBox(height: 6),
            _box(width: 220, height: 12),
          ],
        ),
      ),
    );
  }

  Widget _circle(double size) => Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          color: AppColors.surfaceVariant,
          shape: BoxShape.circle,
        ),
      );

  Widget _box({double? width, required double height, double radius = 6}) =>
      Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant,
          borderRadius: BorderRadius.circular(radius),
        ),
      );
}

class FeedShimmer extends StatelessWidget {
  final int count;
  const FeedShimmer({super.key, this.count = 3});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(count, (_) => const PostShimmer()),
    );
  }
}
