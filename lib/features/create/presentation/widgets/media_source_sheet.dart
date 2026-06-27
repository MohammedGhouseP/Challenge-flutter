import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/post_model.dart';
import '../providers/create_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class MediaSourceSheet extends ConsumerWidget {
  const MediaSourceSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      ),
      builder: (_) => const MediaSourceSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final type = ref.watch(createControllerProvider).type;
    final notifier = ref.read(createControllerProvider.notifier);

    Future<void> handle(Future<void> Function() action) async {
      Navigator.pop(context);
      try {
        await action();
      } catch (e, stackTrace) {
        Helpers.reportError(e, stackTrace);
        if (context.mounted) {
          Helpers.snack(context, 'Could not pick media: $e', isError: true);
        }
      }
    }

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Add media', style: AppTextStyles.headingSmall),
              ),
            ),
            const SizedBox(height: 8),
            _SourceTile(
              icon: AppIcons.photo_camera_outlined,
              label: 'Camera',
              subtitle: 'Take a photo right now',
              onTap: () => handle(() => notifier.pickFromCamera()),
            ),
            _SourceTile(
              icon: AppIcons.photo_library_outlined,
              label: 'Gallery',
              subtitle: type == PostType.challenge
                  ? 'Pick one photo from your library'
                  : 'Pick photos from your library',
              onTap: () => handle(notifier.pickFromGallery),
            ),
            _SourceTile(
              icon: AppIcons.videocam_outlined,
              label: 'Video',
              subtitle: type == PostType.challenge
                  ? 'Pick one video from your library'
                  : 'Pick a video from your library',
              onTap: () => handle(notifier.pickVideo),
            ),
          ],
        ),
      ),
    );
  }
}

class _SourceTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final VoidCallback onTap;

  const _SourceTile({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Container(
        width: 44,
        height: 44,
        decoration: const BoxDecoration(
          color: AppColors.surfaceVariant,
          borderRadius: AppRadii.large,
        ),
        child: Icon(icon, color: AppColors.onSurface, size: 22),
      ),
      title: Text(label, style: AppTextStyles.titleMedium),
      subtitle: Text(subtitle, style: AppTextStyles.bodySmall),
      trailing:
          const Icon(AppIcons.chevron_right_rounded, color: AppColors.muted),
    );
  }
}
