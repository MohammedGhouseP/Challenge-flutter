import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_text_styles.dart';
import '../../../core/utils/helpers.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/xfile_image_preview.dart';
import '../data/story_models.dart';
import '../providers/stories_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class CreateStoryScreen extends ConsumerStatefulWidget {
  const CreateStoryScreen({super.key});

  @override
  ConsumerState<CreateStoryScreen> createState() => _CreateStoryScreenState();
}

class _CreateStoryScreenState extends ConsumerState<CreateStoryScreen> {
  final _picker = ImagePicker();
  final _captionController = TextEditingController();
  XFile? _file;
  StoryMediaType? _mediaType;
  bool _picking = false;
  bool _publishing = false;

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    if (_picking || _publishing) return;
    setState(() => _picking = true);
    try {
      final picked = source == ImageSource.camera
          ? await _picker.pickImage(source: source)
          : await _picker.pickMedia();
      if (picked == null) return;
      final type = await _classify(picked);
      if (type == null) {
        if (mounted) {
          Helpers.snack(context, 'Choose an image or video.', isError: true);
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        _file = picked;
        _mediaType = type;
      });
    } catch (_) {
      if (mounted) {
        Helpers.snack(
          context,
          'Could not open media picker. Check photo/camera permission.',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _publish() async {
    final file = _file;
    final mediaType = _mediaType;
    if (file == null || mediaType == null || _publishing) return;

    setState(() => _publishing = true);
    try {
      await ref.read(storiesRepositoryProvider).createStory(
            mediaFile: file,
            mediaType: mediaType,
            caption: _captionController.text,
          );
      ref.invalidate(storyGroupsProvider);
      if (mounted) context.pop();
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (mounted) Helpers.snack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final file = _file;
    final mediaType = _mediaType;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        title: Text('Create story', style: AppTextStyles.headingSmall),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            AspectRatio(
              aspectRatio: 9 / 14,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: file == null
                    ? _PickerPlaceholder(
                        onGallery: () => _pick(ImageSource.gallery),
                        onCamera: () => _pick(ImageSource.camera),
                        picking: _picking,
                      )
                    : mediaType == StoryMediaType.image
                        ? XFileImagePreview(
                            file: file,
                            fit: BoxFit.cover,
                            placeholderBuilder: (_) =>
                                Container(color: AppColors.surfaceVariant),
                          )
                        : _VideoPickedPlaceholder(file: file),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _captionController,
              maxLength: 220,
              minLines: 2,
              maxLines: 4,
              style: AppTextStyles.bodyMedium,
              cursorColor: AppColors.primary,
              decoration: InputDecoration(
                hintText: 'Add a caption...',
                hintStyle:
                    AppTextStyles.bodyMedium.copyWith(color: AppColors.muted),
                filled: true,
                fillColor: AppColors.surface,
                counterStyle: AppTextStyles.caption,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: AppColors.primary),
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (file != null)
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      label: 'Change',
                      variant: AppButtonVariant.outline,
                      icon: AppIcons.photo_library_outlined,
                      onPressed: _picking || _publishing
                          ? null
                          : () => _pick(ImageSource.gallery),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppButton(
                      label: 'Publish',
                      icon: AppIcons.upload_rounded,
                      loading: _publishing,
                      onPressed: _publish,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _PickerPlaceholder extends StatelessWidget {
  final VoidCallback onGallery;
  final VoidCallback onCamera;
  final bool picking;

  const _PickerPlaceholder({
    required this.onGallery,
    required this.onCamera,
    required this.picking,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surface,
      padding: const EdgeInsets.all(18),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(AppIcons.auto_awesome_rounded,
              color: AppColors.primary, size: 42),
          const SizedBox(height: 18),
          AppButton(
            label: 'Pick media',
            icon: AppIcons.photo_library_outlined,
            loading: picking,
            onPressed: picking ? null : onGallery,
          ),
          const SizedBox(height: 10),
          AppButton(
            label: 'Camera',
            variant: AppButtonVariant.outline,
            icon: AppIcons.photo_camera_outlined,
            onPressed: picking ? null : onCamera,
          ),
        ],
      ),
    );
  }
}

class _VideoPickedPlaceholder extends StatelessWidget {
  final XFile file;

  const _VideoPickedPlaceholder({required this.file});

  @override
  Widget build(BuildContext context) {
    final name = file.name.isNotEmpty ? file.name : p.basename(file.path);
    return Container(
      color: AppColors.black,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(AppIcons.play_circle_outline_rounded,
              color: AppColors.white, size: 54),
          const SizedBox(height: 12),
          Text(
            name.isEmpty ? 'Selected video' : name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.bodyMedium.copyWith(color: AppColors.white),
          ),
        ],
      ),
    );
  }
}

Future<StoryMediaType?> _classify(XFile file) async {
  List<int>? header;
  try {
    header = await file.openRead(0, 16).first;
  } catch (_) {}
  final sourceName = file.name.isNotEmpty ? file.name : file.path;
  final mime = file.mimeType ??
      lookupMimeType(
        sourceName,
        headerBytes: header,
      );
  if (mime != null) {
    if (mime.startsWith('image/')) return StoryMediaType.image;
    if (mime.startsWith('video/')) return StoryMediaType.video;
  }

  final ext = p.extension(sourceName).toLowerCase().replaceFirst('.', '');
  if (['jpg', 'jpeg', 'png', 'gif', 'webp', 'heic', 'heif'].contains(ext)) {
    return StoryMediaType.image;
  }
  if (['mp4', 'mov', 'm4v', 'webm', '3gp'].contains(ext)) {
    return StoryMediaType.video;
  }
  return null;
}
