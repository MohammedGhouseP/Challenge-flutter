import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../shared/models/post_model.dart';
import 'post_video_player.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

/// Renders a post's media:
///  • Single image  → CachedNetworkImage at 1:1
///  • Multiple      → PageView with dot indicator
///  • Video         → PostVideoPlayer
///
/// Wraps the result with a double-tap heart burst.
class PostMediaView extends StatefulWidget {
  final PostModel post;
  final VoidCallback onDoubleTapLike;

  /// If true, restrict to the first media item only (challenge type).
  final bool singleMediaOnly;

  const PostMediaView({
    super.key,
    required this.post,
    required this.onDoubleTapLike,
    this.singleMediaOnly = false,
  });

  @override
  State<PostMediaView> createState() => _PostMediaViewState();
}

class _PostMediaViewState extends State<PostMediaView>
    with SingleTickerProviderStateMixin {
  int _currentPage = 0;
  late final AnimationController _heartCtrl;
  late final Animation<double> _heartScale;
  late final Animation<double> _heartOpacity;

  @override
  void initState() {
    super.initState();
    _heartCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _heartScale = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.4, end: 1.3), weight: 40),
      TweenSequenceItem(tween: Tween(begin: 1.3, end: 1.0), weight: 30),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.8), weight: 30),
    ]).animate(_heartCtrl);
    _heartOpacity = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 30),
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 30),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 40),
    ]).animate(_heartCtrl);
  }

  @override
  void dispose() {
    _heartCtrl.dispose();
    super.dispose();
  }

  void _onDoubleTap() {
    widget.onDoubleTapLike();
    _heartCtrl.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final urls = widget.post.mediaUrls;
    final types = widget.post.mediaTypes;
    if (urls.isEmpty) return const SizedBox.shrink();

    final effectiveUrls = widget.singleMediaOnly ? [urls.first] : urls;
    final effectiveTypes =
        widget.singleMediaOnly && types.isNotEmpty ? [types.first] : types;

    final showCarousel = effectiveUrls.length > 1;

    Widget media;
    if (showCarousel) {
      media = PageView.builder(
        controller: PageController(),
        itemCount: effectiveUrls.length,
        onPageChanged: (i) => setState(() => _currentPage = i),
        itemBuilder: (_, i) => _MediaItem(
          url: effectiveUrls[i],
          type: i < effectiveTypes.length ? effectiveTypes[i] : MediaType.image,
        ),
      );
    } else {
      media = _MediaItem(
        url: effectiveUrls.first,
        type:
            effectiveTypes.isNotEmpty ? effectiveTypes.first : MediaType.image,
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onDoubleTap: _onDoubleTap,
      child: AspectRatio(
        aspectRatio: 1,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            fit: StackFit.expand,
            children: [
              media,
              const _BottomGradient(),
              if (showCarousel) ...[
                Positioned(
                  top: 12,
                  right: 12,
                  child: _CountBadge(
                    text: '${_currentPage + 1}/${effectiveUrls.length}',
                  ),
                ),
                Positioned(
                  bottom: 12,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: _PageDots(
                      count: effectiveUrls.length,
                      index: _currentPage,
                    ),
                  ),
                ),
              ],
              IgnorePointer(
                child: Center(
                  child: AnimatedBuilder(
                    animation: _heartCtrl,
                    builder: (_, __) => Opacity(
                      opacity: _heartOpacity.value,
                      child: Transform.scale(
                        scale: _heartScale.value * 4,
                        child: const Icon(
                          AppIcons.favorite_rounded,
                          color: AppColors.white,
                          size: 36,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MediaItem extends StatelessWidget {
  final String url;
  final MediaType type;
  const _MediaItem({required this.url, required this.type});

  @override
  Widget build(BuildContext context) {
    if (type == MediaType.video) {
      return PostVideoPlayer(url: url);
    }
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      placeholder: (_, __) => Container(color: AppColors.surfaceVariant),
      errorWidget: (_, __, ___) => Container(
        color: AppColors.surfaceVariant,
        child: const Icon(AppIcons.broken_image_outlined,
            color: AppColors.muted, size: 40),
      ),
    );
  }
}

class _BottomGradient extends StatelessWidget {
  const _BottomGradient();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          height: 60,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [
                AppColors.black.withValues(alpha: 0.45),
                AppColors.transparent
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  final String text;
  const _CountBadge({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: AppTextStyles.caption.copyWith(
          color: AppColors.white,
        ),
      ),
    );
  }
}

class _PageDots extends StatelessWidget {
  final int count;
  final int index;
  const _PageDots({required this.count, required this.index});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(count, (i) {
        final active = i == index;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.symmetric(horizontal: 3),
          width: active ? 18 : 6,
          height: 6,
          decoration: BoxDecoration(
            color: active ? AppColors.white : AppColors.white54,
            borderRadius: BorderRadius.circular(3),
          ),
        );
      }),
    );
  }
}
