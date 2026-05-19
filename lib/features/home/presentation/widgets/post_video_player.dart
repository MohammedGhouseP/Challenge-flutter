import 'package:cached_network_image/cached_network_image.dart';
import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../../core/constants/app_colors.dart';

/// Lazy video player. Initializes on first build, autoplays muted, loops.
class PostVideoPlayer extends StatefulWidget {
  final String url;
  final String? posterUrl;

  const PostVideoPlayer({
    super.key,
    required this.url,
    this.posterUrl,
  });

  @override
  State<PostVideoPlayer> createState() => _PostVideoPlayerState();
}

class _PostVideoPlayerState extends State<PostVideoPlayer> {
  VideoPlayerController? _videoController;
  ChewieController? _chewieController;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      final controller =
          VideoPlayerController.networkUrl(Uri.parse(widget.url));
      await controller.initialize();
      await controller.setVolume(0);

      if (!mounted) {
        controller.dispose();
        return;
      }

      setState(() {
        _videoController = controller;
        _chewieController = ChewieController(
          videoPlayerController: controller,
          autoPlay: true,
          looping: true,
          showControls: true,
          allowFullScreen: true,
          allowMuting: true,
          materialProgressColors: ChewieProgressColors(
            playedColor: AppColors.primary,
            handleColor: AppColors.primary,
            backgroundColor: Colors.white24,
            bufferedColor: Colors.white54,
          ),
        );
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _chewieController?.dispose();
    _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return _Placeholder(posterUrl: widget.posterUrl, icon: Icons.error_outline);
    }
    final chewie = _chewieController;
    if (chewie == null) {
      return _Placeholder(
        posterUrl: widget.posterUrl,
        showSpinner: true,
      );
    }
    return Chewie(controller: chewie);
  }
}

class _Placeholder extends StatelessWidget {
  final String? posterUrl;
  final IconData? icon;
  final bool showSpinner;

  const _Placeholder({
    this.posterUrl,
    this.icon,
    this.showSpinner = false,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (posterUrl != null)
          CachedNetworkImage(
            imageUrl: posterUrl!,
            fit: BoxFit.cover,
            placeholder: (_, __) =>
                Container(color: AppColors.surfaceVariant),
            errorWidget: (_, __, ___) =>
                Container(color: AppColors.surfaceVariant),
          )
        else
          Container(color: AppColors.surfaceVariant),
        if (showSpinner)
          const Center(
            child: SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            ),
          )
        else if (icon != null)
          Center(child: Icon(icon, color: Colors.white70, size: 40)),
      ],
    );
  }
}
