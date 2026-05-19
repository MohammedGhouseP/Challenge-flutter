import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/supabase/supabase_client.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/post_model.dart';
import '../../../home/presentation/providers/home_provider.dart';
import '../../../profile/presentation/providers/profile_provider.dart';
import '../providers/create_provider.dart';
import '../widgets/caption_field.dart';
import '../widgets/create_type_sheet.dart';
import '../widgets/keyword_field.dart';
import '../widgets/keyword_hint_banner.dart';
import '../widgets/media_picker_placeholder.dart';
import '../widgets/media_preview_section.dart';
import '../widgets/media_source_sheet.dart';
import '../widgets/more_options_section.dart';
import '../widgets/upload_progress_overlay.dart';
import '../widgets/visibility_selector.dart';

class PostCreationScreen extends ConsumerStatefulWidget {
  final PostType type;
  final String? prefilledKeyword;
  final List<String>? prefilledMediaUrls;

  const PostCreationScreen({
    super.key,
    required this.type,
    this.prefilledKeyword,
    this.prefilledMediaUrls,
  });

  PostCreationScreen.fromArgs(PostCreationArgs args, {Key? key})
      : this(
          key: key,
          type: args.type,
          prefilledKeyword: args.prefilledKeyword,
          prefilledMediaUrls: args.prefilledMediaUrls,
        );

  @override
  ConsumerState<PostCreationScreen> createState() =>
      _PostCreationScreenState();
}

class _PostCreationScreenState extends ConsumerState<PostCreationScreen> {
  late final HashtagTextEditingController _captionController;
  late final TextEditingController _keywordController;

  @override
  void initState() {
    super.initState();
    _captionController = HashtagTextEditingController();
    _keywordController =
        TextEditingController(text: widget.prefilledKeyword ?? '');

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(createControllerProvider.notifier).initWith(
            type: widget.type,
            prefilledKeyword: widget.prefilledKeyword,
            prefilledMediaUrls: widget.prefilledMediaUrls,
          );
    });
  }

  @override
  void dispose() {
    _captionController.dispose();
    _keywordController.dispose();
    super.dispose();
  }

  Future<bool> _confirmDiscard() async {
    final state = ref.read(createControllerProvider);
    if (state.mediaList.isEmpty &&
        state.caption.isEmpty &&
        state.challengeKeyword.isEmpty) {
      return true;
    }
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Discard?', style: AppTextStyles.headingSmall),
        content: Text(
          'You\'ll lose what you\'ve started here.',
          style: AppTextStyles.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard',
                style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _onSubmit() async {
    final created =
        await ref.read(createControllerProvider.notifier).submit();
    if (!mounted || created == null) return;
    // Refresh home feed + challenge bar; short delay so success animation plays.
    ref.invalidate(feedPostsProvider);
    ref.invalidate(challengesBarProvider);
    // Refresh profile so post/challenge counts and grids reflect the new item.
    ref.invalidate(myProfileProvider);
    final uid = SupabaseService.currentUserId;
    if (uid != null) {
      ref.invalidate(
          userPostsProvider((userId: uid, type: PostType.post)));
      ref.invalidate(
          userPostsProvider((userId: uid, type: PostType.challenge)));
    }
    await Future<void>.delayed(const Duration(milliseconds: 1400));
    if (!mounted) return;
    // context.go resets the stack to /home, dropping the create screen.
    context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(createControllerProvider);
    final notifier = ref.read(createControllerProvider.notifier);
    final isChallenge = state.type == PostType.challenge;

    // Show validation errors as snackbars when they change.
    ref.listen<CreateState>(createControllerProvider, (prev, next) {
      if (next.validationError != null &&
          next.validationError != prev?.validationError) {
        Helpers.snack(context, next.validationError!, isError: true);
      }
    });

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard()) {
          if (context.mounted) Navigator.of(context).pop();
        }
      },
      child: Stack(
        children: [
          Scaffold(
            backgroundColor: AppColors.background,
            appBar: AppBar(
              backgroundColor: AppColors.background,
              elevation: 0,
              leading: IconButton(
                icon: const Icon(Icons.close_rounded,
                    color: AppColors.onBackground),
                onPressed: () async {
                  if (await _confirmDiscard()) {
                    if (context.mounted) Navigator.of(context).pop();
                  }
                },
              ),
              title: Text(
                isChallenge ? 'New Challenge' : 'New Post',
                style: AppTextStyles.headingSmall,
              ),
              actions: [
                _SubmitAction(
                  enabled: state.isReadyToSubmit,
                  label: isChallenge ? 'Launch' : 'Share',
                  onTap: _onSubmit,
                ),
                const SizedBox(width: 8),
              ],
            ),
            body: SafeArea(
              top: false,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  if (state.mediaList.isEmpty)
                    MediaPickerPlaceholder(
                      type: state.type,
                      onTap: () => MediaSourceSheet.show(context),
                    )
                  else
                    const MediaPreviewSection(),
                  const SizedBox(height: 22),
                  if (isChallenge) ...[
                    KeywordField(
                      controller: _keywordController,
                      onChanged: notifier.setKeyword,
                      errorText: _keywordError(state),
                    ),
                    const SizedBox(height: 8),
                    const KeywordHintBanner(),
                    const SizedBox(height: 20),
                    Text('Caption (optional)',
                        style: AppTextStyles.titleMedium),
                  ] else
                    Text('Caption', style: AppTextStyles.titleMedium),
                  const SizedBox(height: 8),
                  CaptionField(
                    controller: _captionController,
                    onChanged: notifier.setCaption,
                    hint: isChallenge
                        ? 'Tell people about this challenge...'
                        : 'Write a caption...',
                  ),
                  const SizedBox(height: 22),
                  Text('Who can see this',
                      style: AppTextStyles.titleMedium),
                  const SizedBox(height: 8),
                  VisibilitySelector(
                    value: state.visibility,
                    onChanged: notifier.setVisibility,
                  ),
                  const SizedBox(height: 22),
                  const MoreOptionsSection(),
                ],
              ),
            ),
          ),
          UploadProgressOverlay(
            onRetry: () {
              notifier.resetStatus();
              _onSubmit();
            },
            onCancel: notifier.resetStatus,
          ),
        ],
      ),
    );
  }

  String? _keywordError(CreateState state) {
    if (state.type != PostType.challenge) return null;
    final k = state.challengeKeyword.trim();
    if (k.isEmpty) return null;
    if (k.length < 3) return 'At least 3 characters.';
    if (k.length > 30) return 'Max 30 characters.';
    return null;
  }
}

class _SubmitAction extends StatelessWidget {
  final bool enabled;
  final String label;
  final VoidCallback onTap;

  const _SubmitAction({
    required this.enabled,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.button.copyWith(
      color: enabled ? AppColors.primary : AppColors.muted,
      fontWeight: FontWeight.w700,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: TextButton(
        onPressed: enabled ? onTap : null,
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 14),
        ),
        child: enabled
            ? ShaderMask(
                shaderCallback: (rect) =>
                    AppColors.primaryGradient.createShader(rect),
                blendMode: BlendMode.srcIn,
                child: Text(label, style: style.copyWith(color: Colors.white)),
              )
            : Text(label, style: style),
      ),
    );
  }
}
