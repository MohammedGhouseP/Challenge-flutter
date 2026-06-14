import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/input_sanitizer.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/post_model.dart';
import '../../../create/presentation/widgets/visibility_selector.dart';
import '../../../profile/presentation/providers/profile_provider.dart';
import '../providers/home_provider.dart';

class EditPostScreen extends ConsumerStatefulWidget {
  final PostModel post;

  const EditPostScreen({super.key, required this.post});

  @override
  ConsumerState<EditPostScreen> createState() => _EditPostScreenState();
}

class _EditPostScreenState extends ConsumerState<EditPostScreen> {
  late final TextEditingController _captionController;
  late PostVisibility _visibility;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _captionController = TextEditingController(text: widget.post.caption ?? '');
    _visibility = widget.post.visibility;
  }

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final cleanCaption =
        InputSanitizer.sanitizeCaption(_captionController.text);
    final originalCaption =
        InputSanitizer.sanitizeCaption(widget.post.caption ?? '');
    final captionChanged = cleanCaption != originalCaption;
    final visibilityChanged = _visibility != widget.post.visibility;
    if (!captionChanged && !visibilityChanged) {
      context.pop();
      return;
    }

    setState(() => _saving = true);

    try {
      final updated = await ref.read(homeRepositoryProvider).updatePost(
            postId: widget.post.id,
            caption: cleanCaption,
            visibility: _visibility,
          );

      ref.read(feedPostsProvider.notifier).upsertPost(updated);
      ref.invalidate(userPostsProvider(
        (userId: updated.userId, type: updated.type),
      ));
      ref.invalidate(savedPostFeedProvider);
      ref.invalidate(myProfileProvider);

      if (!mounted) return;
      Helpers.snack(context, 'Post updated.');
      context.pop(updated);
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (mounted) {
        Helpers.snack(context, e.toString(), isError: true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        foregroundColor: AppColors.onBackground,
        title: Text('Edit post', style: AppTextStyles.headingSmall),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor:
                          AlwaysStoppedAnimation<Color>(AppColors.primary),
                    ),
                  )
                : Text(
                    'Save',
                    style: AppTextStyles.titleMedium.copyWith(
                      color: AppColors.primary,
                    ),
                  ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Text('Caption', style: AppTextStyles.titleMedium),
          const SizedBox(height: 8),
          TextField(
            controller: _captionController,
            minLines: 5,
            maxLines: 10,
            maxLength: 2200,
            style: AppTextStyles.bodyMedium,
            cursorColor: AppColors.primary,
            decoration: InputDecoration(
              hintText: 'Write a caption...',
              hintStyle:
                  AppTextStyles.bodyMedium.copyWith(color: AppColors.muted),
              filled: true,
              fillColor: AppColors.surface,
              counterStyle: AppTextStyles.caption,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.primary),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text('Visibility', style: AppTextStyles.titleMedium),
          const SizedBox(height: 10),
          VisibilitySelector(
            value: _visibility,
            onChanged: (value) => setState(() => _visibility = value),
          ),
        ],
      ),
    );
  }
}
