import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/supabase/supabase_client.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/comment_model.dart';
import '../../../../shared/models/post_model.dart';
import '../../../../shared/models/user_model.dart';
import '../../../../shared/widgets/avatar_widget.dart';
import '../../../../shared/widgets/loading_widget.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../reports/data/reports_repository.dart';
import '../../../reports/presentation/widgets/report_bottom_sheet.dart';
import '../providers/home_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

int _resolvedCommentsCount(WidgetRef ref, PostModel post) {
  for (final item in ref.read(feedPostsProvider).posts) {
    if (item.id == post.id) return item.commentsCount;
  }

  final rootState = ref.read(commentsProvider(post));
  if (rootState.hasLoaded || rootState.comments.isNotEmpty) {
    return rootState.comments.fold<int>(
      0,
      (total, comment) => total + 1 + comment.replyCount,
    );
  }

  return post.commentsCount;
}

class CommentBottomSheet extends ConsumerStatefulWidget {
  final PostModel post;
  final ValueChanged<int>? onCommentsCountChanged;

  const CommentBottomSheet({
    super.key,
    required this.post,
    this.onCommentsCountChanged,
  });

  @override
  ConsumerState<CommentBottomSheet> createState() => _CommentBottomSheetState();
}

class _CommentBottomSheetState extends ConsumerState<CommentBottomSheet> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  CommentModel? _replyingTo;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(commentsProvider(widget.post).notifier).ensureLoaded();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    final parent = _replyingTo;
    final ok = await ref
        .read(commentsProvider(widget.post).notifier)
        .add(text, parent: parent);
    if (!mounted) return;
    if (ok) {
      _controller.clear();
      setState(() => _replyingTo = null);
      widget.onCommentsCountChanged?.call(_currentCommentsCount());
    } else {
      final err = ref.read(commentsProvider(widget.post)).error;
      if (err != null) Helpers.snack(context, err, isError: true);
    }
  }

  void _startReply(CommentModel comment) {
    final username = comment.author?.username ?? 'user';
    setState(() => _replyingTo = comment);
    _controller.text = '@$username ';
    _controller.selection = TextSelection.collapsed(
      offset: _controller.text.length,
    );
    _focusNode.requestFocus();
  }

  int _currentCommentsCount() {
    return _resolvedCommentsCount(ref, widget.post);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(commentsProvider(widget.post));

    return DraggableScrollableSheet(
      initialChildSize: 0.65,
      minChildSize: 0.5,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 8),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 4, 8),
                child: Row(
                  children: [
                    Text('Comments', style: AppTextStyles.headingSmall),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(AppIcons.close_rounded,
                          color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: AppColors.divider),
              Expanded(
                child: _CommentList(
                  post: widget.post,
                  state: state,
                  scrollController: scrollController,
                  commentsDisabled: widget.post.commentsDisabled,
                  onCommentsCountChanged: widget.onCommentsCountChanged,
                  onReply: _startReply,
                ),
              ),
              const Divider(height: 1, color: AppColors.divider),
              _CommentInput(
                controller: _controller,
                focusNode: _focusNode,
                isSending: state.isSending,
                commentsDisabled: widget.post.commentsDisabled,
                replyingTo: _replyingTo,
                onCancelReply: () => setState(() => _replyingTo = null),
                onSend: _submit,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CommentList extends ConsumerWidget {
  final PostModel post;
  final CommentsState state;
  final ScrollController scrollController;
  final bool commentsDisabled;
  final ValueChanged<int>? onCommentsCountChanged;
  final ValueChanged<CommentModel> onReply;

  const _CommentList({
    required this.post,
    required this.state,
    required this.scrollController,
    required this.commentsDisabled,
    required this.onReply,
    this.onCommentsCountChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (state.isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: LoadingWidget(),
      );
    }

    final comments = state.comments;
    if (comments.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(AppIcons.chat_bubble_outline_rounded,
                  color: AppColors.muted, size: 48),
              const SizedBox(height: 12),
              Text(
                commentsDisabled ? 'Comments are off.' : 'No comments yet.',
                style: AppTextStyles.bodyMedium,
              ),
              const SizedBox(height: 4),
              Text(
                commentsDisabled
                    ? 'Existing comments will still appear here.'
                    : 'Be the first!',
                style: AppTextStyles.bodySmall,
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      controller: scrollController,
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: comments.length,
      itemBuilder: (_, i) => _CommentTile(
        post: post,
        comment: comments[i],
        onReply: onReply,
        onCommentsCountChanged: onCommentsCountChanged,
      ),
    );
  }
}

class _CommentTile extends ConsumerStatefulWidget {
  final PostModel post;
  final CommentModel comment;
  final ValueChanged<CommentModel> onReply;
  final ValueChanged<int>? onCommentsCountChanged;

  const _CommentTile({
    required this.post,
    required this.comment,
    required this.onReply,
    this.onCommentsCountChanged,
  });

  @override
  ConsumerState<_CommentTile> createState() => _CommentTileState();
}

class _CommentTileState extends ConsumerState<_CommentTile> {
  late final TextEditingController _editController;
  bool _editing = false;
  bool _showReplies = false;

  @override
  void initState() {
    super.initState();
    _editController = TextEditingController(text: widget.comment.content);
  }

  @override
  void didUpdateWidget(covariant _CommentTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_editing && oldWidget.comment.content != widget.comment.content) {
      _editController.text = widget.comment.content;
    }
  }

  @override
  void dispose() {
    _editController.dispose();
    super.dispose();
  }

  void _openProfile(BuildContext context) {
    context.push('/profile/${widget.comment.userId}');
  }

  void _openOptions(BuildContext context) {
    final isMine = widget.comment.userId == SupabaseService.currentUserId;
    if (!isMine) {
      ReportBottomSheet.show(
        context,
        targetType: ReportTargetType.comment,
        targetId: widget.comment.id,
      );
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      ),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(AppIcons.edit_outlined,
                  color: AppColors.onSurface),
              title: Text('Edit', style: AppTextStyles.bodyLarge),
              onTap: () {
                Navigator.pop(context);
                setState(() {
                  _editController.text = widget.comment.content;
                  _editing = true;
                });
              },
            ),
            ListTile(
              leading: const Icon(AppIcons.delete_outline_rounded,
                  color: AppColors.error),
              title: Text(
                'Delete',
                style: AppTextStyles.bodyLarge.copyWith(
                  color: AppColors.error,
                ),
              ),
              onTap: () {
                Navigator.pop(context);
                _delete();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _saveEdit() async {
    final text = _editController.text.trim();
    if (text.isEmpty) return;
    final ok = await ref
        .read(commentsProvider(widget.post).notifier)
        .edit(widget.comment, text);
    if (!mounted) return;
    if (ok) {
      setState(() => _editing = false);
    } else {
      final err = ref.read(commentsProvider(widget.post)).error;
      if (err != null) Helpers.snack(context, err, isError: true);
    }
  }

  Future<void> _delete() async {
    final ok = await ref
        .read(commentsProvider(widget.post).notifier)
        .delete(widget.comment);
    if (!mounted) return;
    if (ok) {
      widget.onCommentsCountChanged?.call(
        _currentCommentsCount(),
      );
      return;
    }
    final err = ref.read(commentsProvider(widget.post)).error;
    if (err != null) Helpers.snack(context, err, isError: true);
  }

  int _currentCommentsCount() {
    return _resolvedCommentsCount(ref, widget.post);
  }

  @override
  Widget build(BuildContext context) {
    final author = widget.comment.author;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onLongPress: () => _openOptions(context),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: () => _openProfile(context),
                  child: AvatarWidget(
                    avatarUrl: author?.avatarUrl,
                    fallbackText: author?.username,
                    size: 32,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _editing ? _editForm() : _readOnlyComment(author),
                ),
                _CommentLikeButton(
                  comment: widget.comment,
                  onTap: () => ref
                      .read(commentsProvider(widget.post).notifier)
                      .toggleLike(widget.comment),
                ),
              ],
            ),
          ),
          if (widget.comment.replyCount > 0) ...[
            Padding(
              padding: const EdgeInsets.only(left: 42, top: 4),
              child: TextButton(
                onPressed: () {
                  setState(() => _showReplies = !_showReplies);
                },
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 30),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  _showReplies
                      ? 'Hide replies'
                      : 'View ${widget.comment.replyCount} replies',
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.primary,
                  ),
                ),
              ),
            ),
            if (_showReplies)
              _RepliesThread(
                post: widget.post,
                parent: widget.comment,
                onCommentsCountChanged: widget.onCommentsCountChanged,
              ),
          ],
        ],
      ),
    );
  }

  Widget _readOnlyComment(UserModel? author) {
    return GestureDetector(
      onTap: () => _openProfile(context),
      behavior: HitTestBehavior.opaque,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              style: AppTextStyles.bodyMedium,
              children: [
                TextSpan(
                  text: '@${author?.username ?? 'unknown'}  ',
                  style: AppTextStyles.titleMedium,
                ),
                TextSpan(text: widget.comment.content),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                Helpers.timeAgo(widget.comment.createdAt),
                style: AppTextStyles.caption,
              ),
              if (widget.comment.isEdited) ...[
                const SizedBox(width: 6),
                Text('(edited)', style: AppTextStyles.caption),
              ],
              const SizedBox(width: 10),
              GestureDetector(
                onTap: () => widget.onReply(widget.comment),
                child: Text(
                  'Reply',
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.muted,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _editForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _editController,
          autofocus: true,
          maxLength: 500,
          minLines: 1,
          maxLines: 4,
          style: AppTextStyles.bodyMedium,
          cursorColor: AppColors.primary,
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: AppColors.surfaceVariant,
            counterStyle: AppTextStyles.caption,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            border: const OutlineInputBorder(
              borderRadius: AppRadii.large,
              borderSide: BorderSide.none,
            ),
          ),
          onSubmitted: (_) => _saveEdit(),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: () {
                _editController.text = widget.comment.content;
                setState(() => _editing = false);
              },
              child: Text('Cancel', style: AppTextStyles.titleMedium),
            ),
            TextButton(
              onPressed: _saveEdit,
              child: Text(
                'Save',
                style: AppTextStyles.titleMedium.copyWith(
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _RepliesThread extends ConsumerStatefulWidget {
  final PostModel post;
  final CommentModel parent;
  final ValueChanged<int>? onCommentsCountChanged;

  const _RepliesThread({
    required this.post,
    required this.parent,
    this.onCommentsCountChanged,
  });

  @override
  ConsumerState<_RepliesThread> createState() => _RepliesThreadState();
}

class _RepliesThreadState extends ConsumerState<_RepliesThread> {
  CommentRepliesArgs get _args =>
      (post: widget.post, parentId: widget.parent.id);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(commentRepliesProvider(_args).notifier).ensureLoaded();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(commentRepliesProvider(_args));
    if (state.isLoading) {
      return const Padding(
        padding: EdgeInsets.only(left: 42, top: 8),
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
          ),
        ),
      );
    }
    if (state.error != null) {
      return Padding(
        padding: const EdgeInsets.only(left: 42, top: 8),
        child: Text(state.error!, style: AppTextStyles.caption),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(left: 42, top: 4),
      child: Column(
        children: [
          for (final reply in state.comments)
            _ReplyTile(
              post: widget.post,
              parent: widget.parent,
              reply: reply,
              onCommentsCountChanged: widget.onCommentsCountChanged,
            ),
        ],
      ),
    );
  }
}

class _ReplyTile extends ConsumerStatefulWidget {
  final PostModel post;
  final CommentModel parent;
  final CommentModel reply;
  final ValueChanged<int>? onCommentsCountChanged;

  const _ReplyTile({
    required this.post,
    required this.parent,
    required this.reply,
    this.onCommentsCountChanged,
  });

  @override
  ConsumerState<_ReplyTile> createState() => _ReplyTileState();
}

class _ReplyTileState extends ConsumerState<_ReplyTile> {
  late final TextEditingController _editController;
  bool _editing = false;

  CommentRepliesArgs get _args =>
      (post: widget.post, parentId: widget.parent.id);

  @override
  void initState() {
    super.initState();
    _editController = TextEditingController(text: widget.reply.content);
  }

  @override
  void didUpdateWidget(covariant _ReplyTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_editing && oldWidget.reply.content != widget.reply.content) {
      _editController.text = widget.reply.content;
    }
  }

  @override
  void dispose() {
    _editController.dispose();
    super.dispose();
  }

  void _openProfile(BuildContext context) {
    context.push('/profile/${widget.reply.userId}');
  }

  void _openOptions(BuildContext context) {
    final isMine = widget.reply.userId == SupabaseService.currentUserId;
    if (!isMine) {
      ReportBottomSheet.show(
        context,
        targetType: ReportTargetType.comment,
        targetId: widget.reply.id,
      );
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      ),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            ListTile(
              leading: const Icon(AppIcons.edit_outlined,
                  color: AppColors.onSurface),
              title: Text('Edit', style: AppTextStyles.bodyLarge),
              onTap: () {
                Navigator.pop(context);
                setState(() {
                  _editController.text = widget.reply.content;
                  _editing = true;
                });
              },
            ),
            ListTile(
              leading: const Icon(AppIcons.delete_outline_rounded,
                  color: AppColors.error),
              title: Text(
                'Delete',
                style: AppTextStyles.bodyLarge.copyWith(color: AppColors.error),
              ),
              onTap: () {
                Navigator.pop(context);
                _delete();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _saveEdit() async {
    final text = _editController.text.trim();
    if (text.isEmpty) return;
    final ok = await ref
        .read(commentRepliesProvider(_args).notifier)
        .edit(widget.reply, text);
    if (!mounted) return;
    if (ok) {
      setState(() => _editing = false);
    } else {
      final err = ref.read(commentRepliesProvider(_args)).error;
      if (err != null) Helpers.snack(context, err, isError: true);
    }
  }

  Future<void> _delete() async {
    final ok = await ref
        .read(commentRepliesProvider(_args).notifier)
        .delete(widget.reply);
    if (!mounted) return;
    if (ok) {
      widget.onCommentsCountChanged?.call(_currentCommentsCount());
      return;
    }
    final err = ref.read(commentRepliesProvider(_args)).error;
    if (err != null) Helpers.snack(context, err, isError: true);
  }

  int _currentCommentsCount() {
    return _resolvedCommentsCount(ref, widget.post);
  }

  @override
  Widget build(BuildContext context) {
    final author = widget.reply.author;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: GestureDetector(
        onLongPress: () => _openOptions(context),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: () => _openProfile(context),
              child: AvatarWidget(
                avatarUrl: author?.avatarUrl,
                fallbackText: author?.username,
                size: 28,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _editing ? _editForm() : _readOnly(author),
            ),
            _CommentLikeButton(
              comment: widget.reply,
              onTap: () => ref
                  .read(commentRepliesProvider(_args).notifier)
                  .toggleLike(widget.reply),
            ),
          ],
        ),
      ),
    );
  }

  Widget _readOnly(UserModel? author) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            style: AppTextStyles.bodyMedium,
            children: [
              TextSpan(
                text: '@${author?.username ?? 'unknown'}  ',
                style: AppTextStyles.titleMedium,
              ),
              TextSpan(text: widget.reply.content),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Text(
              Helpers.timeAgo(widget.reply.createdAt),
              style: AppTextStyles.caption,
            ),
            if (widget.reply.isEdited) ...[
              const SizedBox(width: 6),
              Text('(edited)', style: AppTextStyles.caption),
            ],
          ],
        ),
      ],
    );
  }

  Widget _editForm() {
    return Column(
      children: [
        TextField(
          controller: _editController,
          autofocus: true,
          maxLength: 500,
          minLines: 1,
          maxLines: 4,
          style: AppTextStyles.bodyMedium,
          cursorColor: AppColors.primary,
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: AppColors.surfaceVariant,
            counterStyle: AppTextStyles.caption,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            border: const OutlineInputBorder(
              borderRadius: AppRadii.large,
              borderSide: BorderSide.none,
            ),
          ),
          onSubmitted: (_) => _saveEdit(),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: () {
                _editController.text = widget.reply.content;
                setState(() => _editing = false);
              },
              child: Text('Cancel', style: AppTextStyles.titleMedium),
            ),
            TextButton(
              onPressed: _saveEdit,
              child: Text(
                'Save',
                style: AppTextStyles.titleMedium.copyWith(
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _CommentLikeButton extends StatelessWidget {
  final CommentModel comment;
  final VoidCallback onTap;

  const _CommentLikeButton({
    required this.comment,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = comment.isLiked ? AppColors.error : AppColors.muted;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Column(
        children: [
          IconButton(
            onPressed: onTap,
            icon: Icon(
              comment.isLiked
                  ? AppIcons.favorite_rounded
                  : AppIcons.favorite_outline_rounded,
              color: color,
              size: 18,
            ),
          ),
          if (comment.likesCount > 0)
            Text(
              Helpers.formatCount(comment.likesCount),
              style: AppTextStyles.caption,
            ),
        ],
      ),
    );
  }
}

class _CommentInput extends ConsumerWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool isSending;
  final bool commentsDisabled;
  final CommentModel? replyingTo;
  final VoidCallback onCancelReply;
  final VoidCallback onSend;

  const _CommentInput({
    required this.controller,
    required this.focusNode,
    required this.isSending,
    required this.commentsDisabled,
    required this.replyingTo,
    required this.onCancelReply,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentProfileProvider).valueOrNull;
    if (commentsDisabled) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          MediaQuery.of(context).viewInsets.bottom + 12,
        ),
        child: SafeArea(
          top: false,
          child: Row(
            children: [
              const Icon(
                AppIcons.speaker_notes_off_outlined,
                color: AppColors.muted,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                'Comments are turned off.',
                style: AppTextStyles.bodySmall,
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        12,
        replyingTo == null ? 8 : 6,
        12,
        MediaQuery.of(context).viewInsets.bottom + 8,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (replyingTo != null)
              Padding(
                padding: const EdgeInsets.only(left: 36, right: 4, bottom: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Replying to @${replyingTo!.author?.username ?? 'user'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: onCancelReply,
                      icon: const Icon(AppIcons.close_rounded,
                          color: AppColors.muted, size: 18),
                      visualDensity: VisualDensity.compact,
                      constraints:
                          const BoxConstraints(minWidth: 28, minHeight: 28),
                      padding: EdgeInsets.zero,
                    ),
                  ],
                ),
              ),
            Row(
              children: [
                AvatarWidget(
                  avatarUrl: me?.avatarUrl,
                  fallbackText: me?.username,
                  size: 28,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    style: AppTextStyles.bodyMedium,
                    cursorColor: AppColors.primary,
                    onSubmitted: (_) => onSend(),
                    decoration: InputDecoration(
                      hintText: replyingTo == null
                          ? 'Add a comment...'
                          : 'Write a reply...',
                      hintStyle: AppTextStyles.bodyMedium
                          .copyWith(color: AppColors.muted),
                      filled: true,
                      fillColor: AppColors.surfaceVariant,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      border: const OutlineInputBorder(
                        borderRadius: AppRadii.extraLarge,
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: isSending ? null : onSend,
                  icon: isSending
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(
                                AppColors.primary),
                          ),
                        )
                      : const Icon(AppIcons.send_rounded,
                          color: AppColors.primary),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
