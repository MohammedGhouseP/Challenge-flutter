import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/user_model.dart';

class ProfileHeader extends StatelessWidget {
  final UserModel user;
  final Widget actions;

  const ProfileHeader({
    super.key,
    required this.user,
    required this.actions,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _GradientAvatar(
                avatarUrl: user.avatarUrl,
                fallback: user.username,
              ),
              const SizedBox(width: 18),
              Expanded(child: _StatsRow(user: user)),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            user.displayName ?? user.username,
            style: AppTextStyles.titleLarge.copyWith(fontSize: 15),
          ),
          if (user.bio != null && user.bio!.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              user.bio!,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.onSurface,
                fontSize: 13,
              ),
            ),
          ],
          const SizedBox(height: 14),
          actions,
        ],
      ),
    );
  }
}

class _GradientAvatar extends StatelessWidget {
  final String? avatarUrl;
  final String fallback;
  const _GradientAvatar({required this.avatarUrl, required this.fallback});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: const BoxDecoration(
        gradient: AppColors.primaryGradient,
        shape: BoxShape.circle,
      ),
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: const BoxDecoration(
          color: AppColors.background,
          shape: BoxShape.circle,
        ),
        child: ClipOval(
          child: SizedBox(
            width: 78,
            height: 78,
            child: _avatarChild(),
          ),
        ),
      ),
    );
  }

  Widget _avatarChild() {
    if (avatarUrl != null && avatarUrl!.isNotEmpty) {
      return CachedNetworkImage(
        imageUrl: avatarUrl!,
        fit: BoxFit.cover,
        placeholder: (_, __) => _initials(),
        errorWidget: (_, __, ___) => _initials(),
      );
    }
    return _initials();
  }

  Widget _initials() {
    final letter = fallback.isEmpty ? '?' : fallback[0].toUpperCase();
    return Container(
      decoration: const BoxDecoration(gradient: AppColors.primaryGradient),
      alignment: Alignment.center,
      child: Text(
        letter,
        style: AppTextStyles.displayMedium.copyWith(
          color: Colors.white,
          fontSize: 30,
        ),
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  final UserModel user;
  const _StatsRow({required this.user});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _Stat(value: user.postCount, label: 'Posts'),
        _Stat(value: user.challengeCount, label: 'Challenges'),
        _Stat(
          value: user.followersCount,
          label: 'Followers',
          onTap: () => context.push('/profile/${user.id}/followers'),
        ),
        _Stat(
          value: user.followingCount,
          label: 'Following',
          onTap: () => context.push('/profile/${user.id}/following'),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  final int value;
  final String label;
  final VoidCallback? onTap;

  const _Stat({required this.value, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              Text(
                Helpers.formatCount(value),
                style: AppTextStyles.titleLarge.copyWith(fontSize: 18),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: AppTextStyles.caption.copyWith(fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
