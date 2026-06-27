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
import '../widgets/user_search_sheet.dart';
import '../widgets/visibility_selector.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class PostCreationScreen extends ConsumerStatefulWidget {
  final PostType type;
  final String? prefilledKeyword;
  final List<String>? prefilledMediaUrls;
  final PostModel? quotedPost;

  const PostCreationScreen({
    super.key,
    required this.type,
    this.prefilledKeyword,
    this.prefilledMediaUrls,
    this.quotedPost,
  });

  PostCreationScreen.fromArgs(PostCreationArgs args, {Key? key})
      : this(
          key: key,
          type: args.type,
          prefilledKeyword: args.prefilledKeyword,
          prefilledMediaUrls: args.prefilledMediaUrls,
          quotedPost: args.quotedPost,
        );

  @override
  ConsumerState<PostCreationScreen> createState() => _PostCreationScreenState();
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
            quotedPost: widget.quotedPost,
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
        !state.pollEnabled &&
        state.quotedPost == null &&
        state.challengeKeyword.isEmpty) {
      return true;
    }
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.extraLarge),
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
            child:
                const Text('Discard', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _onSubmit() async {
    final created = await ref.read(createControllerProvider.notifier).submit();
    if (!mounted || created == null) return;
    // Refresh home feed + challenge bar; short delay so success animation plays.
    ref.invalidate(feedPostsProvider);
    ref.invalidate(challengesBarProvider);
    // Refresh profile so post/challenge counts and grids reflect the new item.
    ref.invalidate(myProfileProvider);
    final uid = SupabaseService.currentUserId;
    if (uid != null) {
      ref.invalidate(userPostsProvider((userId: uid, type: PostType.post)));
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
                icon: const Icon(AppIcons.close_rounded,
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
                  if (state.pollEnabled)
                    _PollMediaNotice(onDisable: notifier.togglePoll)
                  else if (state.mediaList.isEmpty)
                    MediaPickerPlaceholder(
                      type: state.type,
                      onTap: () => MediaSourceSheet.show(context),
                    )
                  else
                    const MediaPreviewSection(),
                  const SizedBox(height: AppSpacing.twoXl),
                  if (isChallenge) ...[
                    KeywordField(
                      controller: _keywordController,
                      onChanged: notifier.setKeyword,
                      errorText: _keywordError(state),
                    ),
                    const SizedBox(height: 8),
                    const KeywordHintBanner(),
                    const SizedBox(height: AppSpacing.twoXl),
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
                  if (state.quotedPost != null) ...[
                    const SizedBox(height: 14),
                    _QuotedPostPreview(post: state.quotedPost!),
                  ],
                  if (!isChallenge) ...[
                    const SizedBox(height: 14),
                    _PollComposer(
                      enabled: state.pollEnabled,
                      options: state.pollOptionTexts,
                      onToggle: notifier.togglePoll,
                      onChanged: notifier.setPollOption,
                      onAdd: notifier.addPollOption,
                      onRemove: notifier.removePollOption,
                    ),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      onPressed: state.pollEnabled
                          ? null
                          : () async {
                              final selected = await UserSearchSheet.show(
                                context,
                                selected: state.taggedUsers,
                              );
                              if (selected != null) {
                                notifier.setTaggedUsers(selected);
                              }
                            },
                      icon: const Icon(AppIcons.person_add_alt_1_outlined),
                      label: Text(
                        state.taggedUsers.isEmpty
                            ? 'Tag people'
                            : 'Edit tagged people',
                      ),
                    ),
                    if (state.taggedUsers.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final user in state.taggedUsers)
                            InputChip(
                              avatar: CircleAvatar(
                                backgroundImage: user.avatarUrl == null
                                    ? null
                                    : NetworkImage(user.avatarUrl!),
                                child: user.avatarUrl == null
                                    ? Text(user.username
                                        .substring(0, 1)
                                        .toUpperCase())
                                    : null,
                              ),
                              label: Text('@${user.username}'),
                              onDeleted: () =>
                                  notifier.removeTaggedUser(user.id),
                            ),
                        ],
                      ),
                    ],
                  ],
                  const SizedBox(height: AppSpacing.twoXl),
                  Text('Who can see this', style: AppTextStyles.titleMedium),
                  const SizedBox(height: 8),
                  VisibilitySelector(
                    value: state.visibility,
                    onChanged: notifier.setVisibility,
                  ),
                  const SizedBox(height: AppSpacing.twoXl),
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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: enabled ? AppColors.primaryGradient : null,
          color: enabled ? null : AppColors.surfaceVariant,
          borderRadius: AppRadii.full,
        ),
        child: Material(
          color: AppColors.transparent,
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: AppRadii.full,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.sm,
              ),
              child: Text(
                label,
                style: AppTextStyles.button.copyWith(
                  color: enabled ? AppColors.white : AppColors.textTertiary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PollMediaNotice extends StatelessWidget {
  final VoidCallback onDisable;

  const _PollMediaNotice({required this.onDisable});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.medium,
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(AppIcons.poll_outlined, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Poll posts do not include photos or videos.',
              style: AppTextStyles.bodySmall,
            ),
          ),
          TextButton(
            onPressed: onDisable,
            child: Text('Remove poll', style: AppTextStyles.link),
          ),
        ],
      ),
    );
  }
}

class _PollComposer extends StatelessWidget {
  final bool enabled;
  final List<String> options;
  final VoidCallback onToggle;
  final void Function(int index, String value) onChanged;
  final VoidCallback onAdd;
  final ValueChanged<int> onRemove;

  const _PollComposer({
    required this.enabled,
    required this.options,
    required this.onToggle,
    required this.onChanged,
    required this.onAdd,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.medium,
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          SwitchListTile.adaptive(
            value: enabled,
            onChanged: (_) => onToggle(),
            activeThumbColor: AppColors.primary,
            contentPadding: EdgeInsets.zero,
            secondary:
                const Icon(AppIcons.poll_outlined, color: AppColors.primary),
            title: Text('Add Poll', style: AppTextStyles.titleMedium),
            subtitle: Text(
              'Add 2 to 4 choices. Poll posts cannot include media.',
              style: AppTextStyles.bodySmall,
            ),
          ),
          if (enabled) ...[
            const SizedBox(height: 8),
            for (var i = 0; i < options.length; i++) ...[
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      onChanged: (value) => onChanged(i, value),
                      maxLength: 80,
                      style: AppTextStyles.bodyMedium,
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: 'Option ${i + 1}',
                        filled: true,
                        fillColor: AppColors.surfaceVariant,
                        border: const OutlineInputBorder(
                          borderRadius: AppRadii.medium,
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  if (options.length > 2)
                    IconButton(
                      onPressed: () => onRemove(i),
                      icon: const Icon(AppIcons.remove_circle_outline,
                          color: AppColors.error),
                    ),
                ],
              ),
              if (i != options.length - 1) const SizedBox(height: 8),
            ],
            if (options.length < 4) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: onAdd,
                  icon: const Icon(AppIcons.add_rounded),
                  label: const Text('Add option'),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _QuotedPostPreview extends StatelessWidget {
  final PostModel post;

  const _QuotedPostPreview({required this.post});

  @override
  Widget build(BuildContext context) {
    final thumb = post.mediaUrls.isNotEmpty ? post.mediaUrls.first : null;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.medium,
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: AppRadii.medium,
            child: SizedBox(
              width: 56,
              height: 56,
              child: thumb == null
                  ? Container(
                      color: AppColors.surfaceVariant,
                      child: const Icon(AppIcons.format_quote_rounded,
                          color: AppColors.muted),
                    )
                  : Image.network(
                      thumb,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) =>
                          Container(color: AppColors.surfaceVariant),
                    ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '@${post.author?.username ?? 'unknown'}',
                  style: AppTextStyles.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  post.caption?.trim().isNotEmpty == true
                      ? post.caption!.trim()
                      : 'Quoted post',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
