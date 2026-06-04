import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../shared/models/post_model.dart';

class PostGridTile extends StatefulWidget {
  final PostModel post;
  final VoidCallback onTap;

  const PostGridTile({super.key, required this.post, required this.onTap});

  @override
  State<PostGridTile> createState() => _PostGridTileState();
}

class _PostGridTileState extends State<PostGridTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    )..forward();
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    final url = post.mediaUrls.isNotEmpty ? post.mediaUrls.first : null;
    final isVideo =
        post.mediaTypes.isNotEmpty && post.mediaTypes.first == MediaType.video;
    final isMulti = post.mediaUrls.length > 1;
    final isChallenge = post.type == PostType.challenge;

    return GestureDetector(
      onTap: widget.onTap,
      child: FadeTransition(
        opacity: _fade,
        child: AspectRatio(
          aspectRatio: 1,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (url != null)
                CachedNetworkImage(
                  imageUrl: url,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => Container(
                    color: AppColors.surfaceVariant,
                  ),
                  errorWidget: (_, __, ___) => Container(
                    color: AppColors.surfaceVariant,
                    child: const Icon(Icons.broken_image_outlined,
                        color: AppColors.muted),
                  ),
                )
              else
                Container(
                  color: AppColors.surfaceVariant,
                  padding: const EdgeInsets.all(10),
                  alignment: Alignment.center,
                  child: Text(
                    post.caption?.trim().isNotEmpty == true
                        ? post.caption!.trim()
                        : 'Text proof',
                    textAlign: TextAlign.center,
                    maxLines: 5,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption,
                  ),
                ),
              if (isChallenge)
                const Positioned(
                  top: 6,
                  left: 6,
                  child: _Badge(
                    icon: Icons.emoji_events_rounded,
                    gradient: true,
                  ),
                ),
              if (isMulti)
                const Positioned(
                  top: 6,
                  right: 6,
                  child: _Badge(icon: Icons.collections_outlined),
                ),
              if (isVideo)
                Center(
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.4),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.play_arrow_rounded,
                        color: Colors.white, size: 24),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final IconData icon;
  final bool gradient;
  const _Badge({required this.icon, this.gradient = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: gradient ? null : Colors.black.withValues(alpha: 0.45),
        gradient: gradient ? AppColors.primaryGradient : null,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Icon(icon, color: Colors.white, size: 14),
    );
  }
}
