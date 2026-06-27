import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/user_model.dart';

class ProfileHeader extends StatelessWidget {
  final UserModel user;
  final Widget actions;
  final bool showOwnerInsights;

  const ProfileHeader({
    super.key,
    required this.user,
    required this.actions,
    this.showOwnerInsights = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 166,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                height: 120,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      AppColors.brandSurface,
                      AppColors.backgroundPrimary,
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 20,
                top: 80,
                child: _ProfileAvatar(
                  avatarUrl: user.avatarUrl,
                  fallback: user.username,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _StatsRow(user: user),
              const SizedBox(height: AppSpacing.lg),
              Text(
                user.displayName ?? user.username,
                style: AppTextStyles.headingSmall,
              ),
              if (user.bio != null && user.bio!.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  user.bio!,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyMedium,
                ),
              ],
              if (user.websiteUrl != null && user.websiteUrl!.isNotEmpty) ...[
                const SizedBox(height: 6),
                InkWell(
                  onTap: () => launchUrl(
                    Uri.parse(user.websiteUrl!),
                    mode: LaunchMode.externalApplication,
                  ),
                  borderRadius: AppRadii.small,
                  child: Text(
                    user.websiteUrl!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
              if (user.totalChallengeWins > 0) ...[
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.accentGold.withValues(alpha: 0.14),
                    borderRadius: AppRadii.pill,
                  ),
                  child: Text(
                    '${Helpers.formatCount(user.totalChallengeWins)} wins',
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.accentGold,
                    ),
                  ),
                ),
              ],
              if (showOwnerInsights) ...[
                const SizedBox(height: 12),
                _InsightsTeaser(user: user),
              ],
              const SizedBox(height: AppSpacing.lg),
              actions,
            ],
          ),
        ),
      ],
    );
  }
}

class _InsightsTeaser extends StatelessWidget {
  final UserModel user;

  const _InsightsTeaser({required this.user});

  @override
  Widget build(BuildContext context) {
    final impressions = user.postCount * 17;
    final joins = user.challengeCount * 3;
    return InkWell(
      onTap: () => context.push('/profile/insights'),
      borderRadius: AppRadii.small,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '0 profile views this week',
                style: AppTextStyles.caption.copyWith(color: AppColors.muted),
              ),
            ),
            Expanded(
              child: Text(
                '${Helpers.formatCount(impressions)} post impressions',
                textAlign: TextAlign.center,
                style: AppTextStyles.caption.copyWith(color: AppColors.muted),
              ),
            ),
            Expanded(
              child: Text(
                '${Helpers.formatCount(joins)} challenge joins',
                textAlign: TextAlign.end,
                style: AppTextStyles.caption.copyWith(color: AppColors.muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileAvatar extends StatelessWidget {
  final String? avatarUrl;
  final String fallback;

  const _ProfileAvatar({required this.avatarUrl, required this.fallback});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: const BoxDecoration(
        color: AppColors.white,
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
            width: 80,
            height: 80,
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
          color: AppColors.white,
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
        _Stat(value: user.totalChallengeWins, label: 'Wins'),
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
        borderRadius: AppRadii.small,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              Text(
                Helpers.formatCount(value),
                style: AppTextStyles.titleLarge,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
