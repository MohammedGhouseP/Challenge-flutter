import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_text_styles.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../core/utils/helpers.dart';
import '../../../shared/widgets/avatar_widget.dart';
import '../../home/presentation/widgets/post_video_player.dart';
import '../data/story_models.dart';
import '../providers/stories_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class StoryViewerScreen extends ConsumerStatefulWidget {
  final StoryViewerArgs args;

  const StoryViewerScreen({super.key, required this.args});

  @override
  ConsumerState<StoryViewerScreen> createState() => _StoryViewerScreenState();
}

class _StoryViewerScreenState extends ConsumerState<StoryViewerScreen>
    with SingleTickerProviderStateMixin {
  late int _groupIndex;
  int _storyIndex = 0;
  bool _paused = false;
  late final AnimationController _progress;

  List<StoryGroup> get _groups => widget.args.groups;
  StoryGroup get _group => _groups[_groupIndex];
  StoryModel get _story => _group.stories[_storyIndex];

  @override
  void initState() {
    super.initState();
    _groupIndex =
        widget.args.initialGroupIndex.clamp(0, _groups.length - 1).toInt();
    _progress = AnimationController(vsync: this)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _next();
      });
    _startStory();
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  void _startStory() {
    if (_groups.isEmpty || _group.stories.isEmpty) return;
    _paused = false;
    ref.read(storiesRepositoryProvider).markViewed(_story);
    _progress
      ..stop()
      ..reset()
      ..duration = _story.mediaType == StoryMediaType.video
          ? const Duration(seconds: 8)
          : const Duration(seconds: 5)
      ..forward();
  }

  void _setPaused(bool paused) {
    if (_paused != paused && mounted) {
      setState(() => _paused = paused);
    } else {
      _paused = paused;
    }

    if (paused) {
      _progress.stop();
    } else {
      _progress.forward();
    }
  }

  void _next() {
    if (_storyIndex < _group.stories.length - 1) {
      setState(() => _storyIndex++);
      _startStory();
      return;
    }
    if (_groupIndex < _groups.length - 1) {
      setState(() {
        _groupIndex++;
        _storyIndex = 0;
      });
      _startStory();
      return;
    }
    if (mounted) context.pop();
  }

  void _previous() {
    if (_progress.value > 0.18) {
      _progress
        ..stop()
        ..reset()
        ..forward();
      return;
    }
    if (_storyIndex > 0) {
      setState(() => _storyIndex--);
      _startStory();
      return;
    }
    if (_groupIndex > 0) {
      setState(() {
        _groupIndex--;
        _storyIndex = _group.stories.length - 1;
      });
      _startStory();
    }
  }

  Future<void> _deleteStory() async {
    _setPaused(true);
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Delete story?', style: AppTextStyles.headingSmall),
        content: Text(
          'This removes it for everyone.',
          style: AppTextStyles.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child:
                const Text('Delete', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (ok != true) {
      _setPaused(false);
      return;
    }
    try {
      await ref.read(storiesRepositoryProvider).deleteStory(_story.id);
      ref.invalidate(storyGroupsProvider);
      if (mounted) context.pop();
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (!mounted) return;
      Helpers.snack(context, e.toString(), isError: true);
      _setPaused(false);
    }
  }

  void _showViewers() {
    _setPaused(true);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _StoryViewersSheet(storyId: _story.id),
    ).whenComplete(() {
      if (mounted) _setPaused(false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isMine = _story.userId == SupabaseService.currentUserId;

    return Scaffold(
      backgroundColor: AppColors.black,
      body: GestureDetector(
        onTapUp: (details) {
          final width = MediaQuery.of(context).size.width;
          if (details.localPosition.dx < width * 0.42) {
            _previous();
          } else {
            _next();
          }
        },
        onLongPressStart: (_) => _setPaused(true),
        onLongPressEnd: (_) => _setPaused(false),
        onVerticalDragEnd: (details) {
          if ((details.primaryVelocity ?? 0) > 450) context.pop();
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            _StoryMedia(story: _story, paused: _paused),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.center,
                  colors: [AppColors.black87, AppColors.transparent],
                ),
              ),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.center,
                  colors: [AppColors.black87, AppColors.transparent],
                ),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  _ProgressBars(
                    count: _group.stories.length,
                    currentIndex: _storyIndex,
                    progress: _progress,
                  ),
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        AvatarWidget(
                          avatarUrl: _group.user?.avatarUrl,
                          fallbackText: _group.user?.username,
                          size: 34,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '@${_group.user?.username ?? 'story'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.titleMedium.copyWith(
                              color: AppColors.white,
                            ),
                          ),
                        ),
                        if (isMine)
                          TextButton.icon(
                            onPressed: _showViewers,
                            icon: const Icon(AppIcons.visibility_outlined,
                                color: AppColors.white70, size: 18),
                            label: Text(
                              Helpers.formatCount(_story.viewsCount),
                              style: AppTextStyles.titleMedium.copyWith(
                                color: AppColors.white,
                              ),
                            ),
                          ),
                        if (isMine)
                          IconButton(
                            onPressed: _deleteStory,
                            icon: const Icon(AppIcons.delete_outline_rounded,
                                color: AppColors.white70),
                          ),
                        IconButton(
                          onPressed: () => context.pop(),
                          icon: const Icon(AppIcons.close_rounded,
                              color: AppColors.white),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  if (_story.caption?.trim().isNotEmpty == true)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 0, 18, 28),
                      child: Text(
                        _story.caption!.trim(),
                        textAlign: TextAlign.center,
                        style: AppTextStyles.bodyLarge.copyWith(
                          color: AppColors.white,
                          shadows: const [
                            Shadow(blurRadius: 10, color: AppColors.black),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StoryMedia extends StatelessWidget {
  final StoryModel story;
  final bool paused;

  const _StoryMedia({required this.story, required this.paused});

  @override
  Widget build(BuildContext context) {
    if (story.mediaType == StoryMediaType.video) {
      return PostVideoPlayer(
        url: story.mediaUrl,
        paused: paused,
        showControls: false,
      );
    }
    return CachedNetworkImage(
      imageUrl: story.mediaUrl,
      fit: BoxFit.contain,
      placeholder: (_, __) => Container(color: AppColors.black),
      errorWidget: (_, __, ___) => Container(
        color: AppColors.black,
        alignment: Alignment.center,
        child: const Icon(AppIcons.broken_image_outlined,
            color: AppColors.white70, size: 42),
      ),
    );
  }
}

class _ProgressBars extends StatelessWidget {
  final int count;
  final int currentIndex;
  final AnimationController progress;

  const _ProgressBars({
    required this.count,
    required this.currentIndex,
    required this.progress,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      child: Row(
        children: List.generate(count, (index) {
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: Container(
                  height: 3,
                  color: AppColors.white24,
                  child: AnimatedBuilder(
                    animation: progress,
                    builder: (_, __) {
                      final value = index < currentIndex
                          ? 1.0
                          : index == currentIndex
                              ? progress.value
                              : 0.0;
                      return Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: value,
                          child: Container(color: AppColors.white),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _StoryViewersSheet extends ConsumerWidget {
  final String storyId;

  const _StoryViewersSheet({required this.storyId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final viewers = ref.watch(storyViewersProvider(storyId));
    return SafeArea(
      child: SizedBox(
        height: 360,
        child: viewers.when(
          loading: () => const Center(
            child: CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
            ),
          ),
          error: (e, _) => Center(
            child: Text(e.toString(), style: AppTextStyles.bodyMedium),
          ),
          data: (items) {
            if (items.isEmpty) {
              return Center(
                child: Text('No views yet', style: AppTextStyles.bodyMedium),
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              itemCount: items.length,
              separatorBuilder: (_, __) =>
                  const Divider(color: AppColors.divider),
              itemBuilder: (_, index) {
                final item = items[index];
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: AvatarWidget(
                    avatarUrl: item.user.avatarUrl,
                    fallbackText: item.user.username,
                    size: 40,
                  ),
                  title: Text('@${item.user.username}',
                      style: AppTextStyles.titleMedium),
                  subtitle: Text(
                    Helpers.timeAgo(item.viewedAt),
                    style: AppTextStyles.caption,
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
