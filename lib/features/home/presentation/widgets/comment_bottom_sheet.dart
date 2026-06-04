import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/comment_model.dart';
import '../../../../shared/models/post_model.dart';
import '../../../../shared/widgets/avatar_widget.dart';
import '../../../../shared/widgets/loading_widget.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../reports/data/reports_repository.dart';
import '../../../reports/presentation/widgets/report_bottom_sheet.dart';
import '../providers/home_provider.dart';

class CommentBottomSheet extends ConsumerStatefulWidget {
  final PostModel post;
  const CommentBottomSheet({super.key, required this.post});

  @override
  ConsumerState<CommentBottomSheet> createState() => _CommentBottomSheetState();
}

class _CommentBottomSheetState extends ConsumerState<CommentBottomSheet> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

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
    final ok = await ref.read(commentsProvider(widget.post).notifier).add(text);
    if (!mounted) return;
    if (ok) {
      _controller.clear();
    } else {
      final err = ref.read(commentsProvider(widget.post)).error;
      if (err != null) Helpers.snack(context, err, isError: true);
    }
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
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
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
                      icon: const Icon(Icons.close_rounded,
                          color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: AppColors.divider),
              Expanded(
                child: _CommentList(
                  state: state,
                  scrollController: scrollController,
                  commentsDisabled: widget.post.commentsDisabled,
                ),
              ),
              const Divider(height: 1, color: AppColors.divider),
              _CommentInput(
                controller: _controller,
                focusNode: _focusNode,
                isSending: state.isSending,
                commentsDisabled: widget.post.commentsDisabled,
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
  final CommentsState state;
  final ScrollController scrollController;
  final bool commentsDisabled;

  const _CommentList({
    required this.state,
    required this.scrollController,
    required this.commentsDisabled,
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
              const Icon(Icons.chat_bubble_outline_rounded,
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
      itemBuilder: (_, i) => _CommentTile(comment: comments[i]),
    );
  }
}

class _CommentTile extends StatelessWidget {
  final CommentModel comment;
  const _CommentTile({required this.comment});

  void _openProfile(BuildContext context) {
    context.push('/profile/${comment.userId}');
  }

  @override
  Widget build(BuildContext context) {
    final author = comment.author;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: GestureDetector(
        onLongPress: () => ReportBottomSheet.show(
          context,
          targetType: ReportTargetType.comment,
          targetId: comment.id,
        ),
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
              child: GestureDetector(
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
                          TextSpan(text: comment.content),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      Helpers.timeAgo(comment.createdAt),
                      style: AppTextStyles.caption,
                    ),
                  ],
                ),
              ),
            ),
            IconButton(
              onPressed: () {},
              icon: const Icon(Icons.favorite_outline_rounded,
                  color: AppColors.muted, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}

class _CommentInput extends ConsumerWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool isSending;
  final bool commentsDisabled;
  final VoidCallback onSend;

  const _CommentInput({
    required this.controller,
    required this.focusNode,
    required this.isSending,
    required this.commentsDisabled,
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
                Icons.speaker_notes_off_outlined,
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
        8,
        12,
        MediaQuery.of(context).viewInsets.bottom + 8,
      ),
      child: SafeArea(
        top: false,
        child: Row(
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
                  hintText: 'Add a comment...',
                  hintStyle:
                      AppTextStyles.bodyMedium.copyWith(color: AppColors.muted),
                  filled: true,
                  fillColor: AppColors.surfaceVariant,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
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
                        valueColor:
                            AlwaysStoppedAnimation<Color>(AppColors.primary),
                      ),
                    )
                  : const Icon(Icons.send_rounded, color: AppColors.primary),
            ),
          ],
        ),
      ),
    );
  }
}
