import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_text_styles.dart';
import '../../../shared/widgets/avatar_widget.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../data/story_models.dart';
import '../providers/stories_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class HomeStoriesRow extends ConsumerWidget {
  const HomeStoriesRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groupsAsync = ref.watch(storyGroupsProvider);
    final me = ref.watch(currentProfileProvider).valueOrNull;

    return groupsAsync.when(
      loading: () => const SizedBox(
        height: 88,
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
            ),
          ),
        ),
      ),
      error: (_, __) => const SizedBox.shrink(),
      data: (groups) {
        final ownIndex = groups.indexWhere((group) => group.isMine);
        final ownGroup = ownIndex == -1 ? null : groups[ownIndex];
        final otherGroups = groups.where((group) => !group.isMine).toList();
        final visibleGroups = [
          if (ownGroup != null) ownGroup,
          ...otherGroups,
        ];

        return SizedBox(
          height: 88,
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
            scrollDirection: Axis.horizontal,
            itemBuilder: (_, index) {
              if (index == 0) {
                return _StoryCircle(
                  label: 'Your story',
                  avatarUrl: me?.avatarUrl ?? ownGroup?.user?.avatarUrl,
                  fallback: me?.username ?? ownGroup?.user?.username,
                  hasStory: ownGroup != null,
                  isMine: true,
                  hasUnwatched: false,
                  onTap: () {
                    if (ownGroup == null) {
                      context.push('/stories/create');
                    } else {
                      context.push(
                        '/stories',
                        extra: StoryViewerArgs(
                          groups: visibleGroups,
                          initialGroupIndex: 0,
                        ),
                      );
                    }
                  },
                );
              }

              final group = otherGroups[index - 1];
              final initialGroupIndex =
                  visibleGroups.indexWhere((g) => g.userId == group.userId);
              if (initialGroupIndex == -1) return const SizedBox.shrink();
              return _StoryCircle(
                label: '@${group.user?.username ?? 'story'}',
                avatarUrl: group.user?.avatarUrl,
                fallback: group.user?.username,
                hasStory: true,
                isMine: false,
                hasUnwatched: group.hasUnwatched,
                onTap: () => context.push(
                  '/stories',
                  extra: StoryViewerArgs(
                    groups: visibleGroups,
                    initialGroupIndex: initialGroupIndex,
                  ),
                ),
              );
            },
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemCount: 1 + otherGroups.length,
          ),
        );
      },
    );
  }
}

class _StoryCircle extends StatefulWidget {
  final String label;
  final String? avatarUrl;
  final String? fallback;
  final bool hasStory;
  final bool isMine;
  final bool hasUnwatched;
  final VoidCallback onTap;

  const _StoryCircle({
    required this.label,
    required this.avatarUrl,
    required this.fallback,
    required this.hasStory,
    required this.isMine,
    required this.hasUnwatched,
    required this.onTap,
  });

  @override
  State<_StoryCircle> createState() => _StoryCircleState();
}

class _StoryCircleState extends State<_StoryCircle>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ringController = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  );

  @override
  void initState() {
    super.initState();
    _syncRing();
  }

  @override
  void didUpdateWidget(covariant _StoryCircle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.hasUnwatched != oldWidget.hasUnwatched ||
        widget.hasStory != oldWidget.hasStory) {
      _syncRing();
    }
  }

  void _syncRing() {
    if (widget.hasStory && widget.hasUnwatched) {
      _ringController.repeat();
    } else {
      _ringController.stop();
      _ringController.value = 0;
    }
  }

  @override
  void dispose() {
    _ringController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      child: SizedBox(
        width: 68,
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                _StoryAvatar(
                  avatarUrl: widget.avatarUrl,
                  fallback: widget.fallback,
                  hasStory: widget.hasStory,
                  hasUnwatched: widget.hasUnwatched,
                  ringController: _ringController,
                ),
                if (widget.isMine && !widget.hasStory)
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.white, width: 2),
                      ),
                      child: const Icon(
                        AppIcons.add_rounded,
                        color: AppColors.white,
                        size: 12,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppTextStyles.labelSmall.copyWith(
                color:
                    widget.isMine ? AppColors.textSecondary : AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StoryAvatar extends StatelessWidget {
  final String? avatarUrl;
  final String? fallback;
  final bool hasStory;
  final bool hasUnwatched;
  final Animation<double> ringController;

  const _StoryAvatar({
    required this.avatarUrl,
    required this.fallback,
    required this.hasStory,
    required this.hasUnwatched,
    required this.ringController,
  });

  @override
  Widget build(BuildContext context) {
    final avatar = AvatarWidget(
      avatarUrl: avatarUrl,
      fallbackText: fallback,
      size: 60,
    );

    if (!hasStory) {
      return Container(
        width: 68,
        height: 68,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.borderDefault),
        ),
        child: avatar,
      );
    }

    final ring = hasUnwatched
        ? RotationTransition(
            turns: ringController,
            child: Container(
              width: 68,
              height: 68,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: SweepGradient(
                  colors: [
                    AppColors.brandPrimary,
                    AppColors.brandLight,
                    AppColors.brandPrimary,
                  ],
                ),
              ),
            ),
          )
        : Container(
            width: 68,
            height: 68,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.borderDefault,
            ),
          );

    return SizedBox(
      width: 68,
      height: 68,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ring,
          Container(
            width: 64,
            height: 64,
            padding: const EdgeInsets.all(2),
            decoration: const BoxDecoration(
              color: AppColors.white,
              shape: BoxShape.circle,
            ),
            child: avatar,
          ),
        ],
      ),
    );
  }
}
