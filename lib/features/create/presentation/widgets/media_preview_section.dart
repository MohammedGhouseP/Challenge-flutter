import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../shared/models/post_model.dart';
import '../../../../shared/widgets/xfile_image_preview.dart';
import '../../../home/presentation/widgets/post_video_player.dart';
import '../providers/create_provider.dart';
import 'media_source_sheet.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class MediaPreviewSection extends ConsumerWidget {
  const MediaPreviewSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(createControllerProvider);
    final notifier = ref.read(createControllerProvider.notifier);

    if (state.mediaList.isEmpty) return const SizedBox.shrink();

    final isChallenge = state.type == PostType.challenge;
    final primary = state.mediaList[state.primaryIndex.clamp(
      0,
      state.mediaList.length - 1,
    )];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Stack(
              fit: StackFit.expand,
              children: [
                _MediaPreview(media: primary),
                IgnorePointer(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      height: 60,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [
                            AppColors.black.withValues(alpha: 0.4),
                            AppColors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (primary.mediaType == MediaType.video) const _VideoOverlay(),
                if (primary.videoDuration != null)
                  Positioned(
                    top: 10,
                    right: 10,
                    child: _DurationChip(
                      duration: primary.videoDuration!,
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (isChallenge)
          _ReplaceButton(onTap: () => MediaSourceSheet.show(context))
        else
          _ThumbnailStrip(
            state: state,
            onSelect: notifier.setPrimaryIndex,
            onDelete: notifier.removeMedia,
            onReorder: notifier.reorderMedia,
            onAdd: () => MediaSourceSheet.show(context),
          ),
      ],
    );
  }
}

class _MediaPreview extends StatelessWidget {
  final PickedMedia media;
  const _MediaPreview({required this.media});

  @override
  Widget build(BuildContext context) {
    if (media.isRemote) {
      if (media.mediaType == MediaType.video) {
        return PostVideoPlayer(url: media.remoteUrl!);
      }
      return CachedNetworkImage(
        imageUrl: media.remoteUrl!,
        fit: BoxFit.cover,
        placeholder: (_, __) => Container(color: AppColors.surfaceVariant),
        errorWidget: (_, __, ___) => Container(
          color: AppColors.surfaceVariant,
          child: const Icon(AppIcons.broken_image_outlined,
              color: AppColors.muted),
        ),
      );
    }
    final file = media.file;
    if (file == null) {
      return Container(color: AppColors.surfaceVariant);
    }
    if (media.mediaType == MediaType.image) {
      return XFileImagePreview(
        file: file,
        fit: BoxFit.cover,
        placeholderBuilder: (_) => Container(color: AppColors.surfaceVariant),
        errorBuilder: (_) => Container(color: AppColors.surfaceVariant),
      );
    }
    // Video: dark placeholder; the play overlay above marks it as video.
    return Container(
      color: AppColors.surfaceVariant,
      alignment: Alignment.center,
      child: const Icon(AppIcons.movie_creation_outlined,
          color: AppColors.muted, size: 56),
    );
  }
}

class _VideoOverlay extends StatelessWidget {
  const _VideoOverlay();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: AppColors.black.withValues(alpha: 0.45),
          shape: BoxShape.circle,
        ),
        child: const Icon(AppIcons.play_arrow_rounded,
            color: AppColors.white, size: 34),
      ),
    );
  }
}

class _DurationChip extends StatelessWidget {
  final Duration duration;
  const _DurationChip({required this.duration});

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString();
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        _fmt(duration),
        style: AppTextStyles.caption.copyWith(color: AppColors.white),
      ),
    );
  }
}

class _ReplaceButton extends StatelessWidget {
  final VoidCallback onTap;
  const _ReplaceButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: const Icon(AppIcons.swap_horiz_rounded, color: AppColors.onSurface),
      label: Text('Replace media',
          style: AppTextStyles.button.copyWith(color: AppColors.onSurface)),
      style: OutlinedButton.styleFrom(
        side: const BorderSide(color: AppColors.border),
        minimumSize: const Size.fromHeight(44),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }
}

class _ThumbnailStrip extends StatelessWidget {
  final CreateState state;
  final ValueChanged<int> onSelect;
  final ValueChanged<int> onDelete;
  final void Function(int, int) onReorder;
  final VoidCallback onAdd;

  const _ThumbnailStrip({
    required this.state,
    required this.onSelect,
    required this.onDelete,
    required this.onReorder,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final items = state.mediaList;
    final canAddMore = items.length < 10;

    return SizedBox(
      height: 72,
      child: Row(
        children: [
          Expanded(
            child: ReorderableListView.builder(
              scrollDirection: Axis.horizontal,
              buildDefaultDragHandles: false,
              padding: EdgeInsets.zero,
              proxyDecorator: (child, _, __) =>
                  Material(color: AppColors.transparent, child: child),
              onReorder: onReorder,
              itemCount: items.length,
              itemBuilder: (_, i) {
                final m = items[i];
                final active = i == state.primaryIndex;
                return Padding(
                  key: ValueKey('m_$i${m.localPath}${m.remoteUrl}'),
                  padding: const EdgeInsets.only(right: 8),
                  child: ReorderableDelayedDragStartListener(
                    index: i,
                    child: _Thumbnail(
                      media: m,
                      active: active,
                      onTap: () => onSelect(i),
                      onDelete: () => onDelete(i),
                    ),
                  ),
                );
              },
            ),
          ),
          if (canAddMore) _AddButton(onTap: onAdd),
        ],
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  final PickedMedia media;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _Thumbnail({
    required this.media,
    required this.active,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final thumb = ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 60,
        height: 60,
        child: _ThumbContent(media: media),
      ),
    );

    return GestureDetector(
      onTap: onTap,
      onLongPress: () => _showDeleteSheet(context),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              gradient: active ? AppColors.primaryGradient : null,
              color: active ? null : AppColors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: thumb,
          ),
          if (media.mediaType == MediaType.video)
            const Positioned(
              right: 4,
              bottom: 4,
              child: Icon(AppIcons.play_arrow_rounded,
                  color: AppColors.white, size: 16),
            ),
          Positioned(
            top: -4,
            right: -4,
            child: GestureDetector(
              onTap: onDelete,
              child: Container(
                width: 20,
                height: 20,
                decoration: const BoxDecoration(
                  color: AppColors.error,
                  shape: BoxShape.circle,
                ),
                child: const Icon(AppIcons.close_rounded,
                    color: AppColors.white, size: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showDeleteSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => SafeArea(
        top: false,
        child: ListTile(
          leading: const Icon(AppIcons.delete_outline, color: AppColors.error),
          title: Text('Remove media', style: AppTextStyles.bodyLarge),
          onTap: () {
            Navigator.pop(context);
            onDelete();
          },
        ),
      ),
    );
  }
}

class _ThumbContent extends StatelessWidget {
  final PickedMedia media;
  const _ThumbContent({required this.media});

  @override
  Widget build(BuildContext context) {
    if (media.isRemote) {
      if (media.mediaType == MediaType.video) {
        return Container(
          color: AppColors.surfaceVariant,
          alignment: Alignment.center,
          child: const Icon(AppIcons.movie_creation_outlined,
              color: AppColors.muted),
        );
      }
      return CachedNetworkImage(
        imageUrl: media.remoteUrl!,
        fit: BoxFit.cover,
        placeholder: (_, __) => Container(color: AppColors.surfaceVariant),
        errorWidget: (_, __, ___) => Container(color: AppColors.surfaceVariant),
      );
    }
    final file = media.file;
    if (file == null) return Container(color: AppColors.surfaceVariant);
    if (media.mediaType == MediaType.image) {
      return XFileImagePreview(
        file: file,
        fit: BoxFit.cover,
        placeholderBuilder: (_) => Container(color: AppColors.surfaceVariant),
        errorBuilder: (_) => Container(color: AppColors.surfaceVariant),
      );
    }
    return Container(
      color: AppColors.surfaceVariant,
      alignment: Alignment.center,
      child:
          const Icon(AppIcons.movie_creation_outlined, color: AppColors.muted),
    );
  }
}

class _AddButton extends StatelessWidget {
  final VoidCallback onTap;
  const _AddButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 60,
        height: 60,
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border, width: 1),
        ),
        child: const Icon(AppIcons.add_rounded,
            color: AppColors.onSurface, size: 24),
      ),
    );
  }
}
