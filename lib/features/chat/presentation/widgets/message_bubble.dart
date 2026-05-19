import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/supabase/supabase_client.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/message_model.dart';
import '../../../../shared/widgets/avatar_widget.dart';
import '../../../explore/presentation/screens/post_modal_viewer.dart';
import '../providers/chat_provider.dart';
import 'image_viewer_dialog.dart';

class MessageBubble extends ConsumerWidget {
  final MessageModel message;
  final bool isGroup;
  final bool showSenderName;
  final bool showAvatar;

  const MessageBubble({
    super.key,
    required this.message,
    this.isGroup = false,
    this.showSenderName = false,
    this.showAvatar = false,
  });

  bool get _isMine => message.senderId == SupabaseService.currentUserId;

  String _timeLabel(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = _isMine;
    final align = mine ? Alignment.centerRight : Alignment.centerLeft;
    final crossAxis =
        mine ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    final mainAxis =
        mine ? MainAxisAlignment.end : MainAxisAlignment.start;
    final maxWidth = MediaQuery.of(context).size.width * 0.75;

    Widget body = _BubbleBody(message: message, mine: mine);

    return Align(
      alignment: align,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
        child: Column(
          crossAxisAlignment: crossAxis,
          children: [
            if (isGroup && showSenderName && !mine && message.sender != null)
              Padding(
                padding: const EdgeInsets.only(left: 38, bottom: 2),
                child: Text(
                  '@${message.sender!.username}',
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: mainAxis,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (!mine && isGroup)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: showAvatar
                        ? GestureDetector(
                            onTap: () =>
                                context.push('/profile/${message.senderId}'),
                            child: AvatarWidget(
                              avatarUrl: message.sender?.avatarUrl,
                              fallbackText: message.sender?.username,
                              size: 24,
                            ),
                          )
                        : const SizedBox(width: 24),
                  ),
                Flexible(
                  child: GestureDetector(
                    onLongPress: () => _showActions(context, ref),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxWidth),
                      child: body,
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: EdgeInsets.only(
                top: 2,
                left: !mine && isGroup ? 38 : 4,
                right: 4,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _timeLabel(message.createdAt),
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.muted,
                      fontSize: 10,
                    ),
                  ),
                  if (mine) ...[
                    const SizedBox(width: 4),
                    _ReadReceipt(isRead: message.isRead),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showActions(BuildContext context, WidgetRef ref) async {
    final mine = _isMine;
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (message.type == MessageType.text && !message.isDeleted)
              ListTile(
                leading:
                    const Icon(Icons.copy_rounded, color: AppColors.onSurface),
                title: Text('Copy', style: AppTextStyles.bodyLarge),
                onTap: () => Navigator.pop(context, 'copy'),
              ),
            ListTile(
              leading: const Icon(Icons.emoji_emotions_outlined,
                  color: AppColors.onSurface),
              title: Text('React', style: AppTextStyles.bodyLarge),
              onTap: () => Navigator.pop(context, 'react'),
            ),
            if (mine && !message.isDeleted)
              ListTile(
                leading:
                    const Icon(Icons.delete_outline, color: AppColors.error),
                title: Text('Delete',
                    style: AppTextStyles.bodyLarge
                        .copyWith(color: AppColors.error)),
                onTap: () => Navigator.pop(context, 'delete'),
              ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
    if (action == 'copy' && message.content != null) {
      await Clipboard.setData(ClipboardData(text: message.content!));
      if (context.mounted) Helpers.snack(context, 'Copied');
    } else if (action == 'delete') {
      await ref
          .read(messagesProvider(message.chatId).notifier)
          .deleteMessage(message.id);
    } else if (action == 'react' && context.mounted) {
      Helpers.snack(context, 'Reactions coming soon.');
    }
  }
}

class _BubbleBody extends StatelessWidget {
  final MessageModel message;
  final bool mine;
  const _BubbleBody({required this.message, required this.mine});

  BorderRadius get _radius => BorderRadius.only(
        topLeft: const Radius.circular(18),
        topRight: const Radius.circular(18),
        bottomLeft: Radius.circular(mine ? 18 : 4),
        bottomRight: Radius.circular(mine ? 4 : 18),
      );

  Decoration _decoration() => BoxDecoration(
        gradient: mine ? AppColors.primaryGradient : null,
        color: mine ? null : AppColors.surfaceVariant,
        borderRadius: _radius,
      );

  @override
  Widget build(BuildContext context) {
    if (message.isDeleted) {
      return _wrapper(
        child: Text(
          'Message deleted',
          style: AppTextStyles.bodyMedium.copyWith(
            color: mine ? Colors.white70 : AppColors.muted,
            fontStyle: FontStyle.italic,
          ),
        ),
      );
    }

    switch (message.type) {
      case MessageType.text:
        return _wrapper(
          child: Text(
            message.content ?? '',
            style: AppTextStyles.bodyMedium.copyWith(
              color: mine ? Colors.white : AppColors.onSurface,
            ),
          ),
        );
      case MessageType.image:
        return _MediaBubble(
          radius: _radius,
          child: GestureDetector(
            onTap: () => message.mediaUrl == null
                ? null
                : ImageViewer.open(context, message.mediaUrl!),
            child: CachedNetworkImage(
              imageUrl: message.mediaUrl ?? '',
              fit: BoxFit.cover,
              width: double.infinity,
              placeholder: (_, __) => Container(
                height: 180,
                color: AppColors.surfaceVariant,
              ),
              errorWidget: (_, __, ___) => Container(
                height: 180,
                color: AppColors.surfaceVariant,
                alignment: Alignment.center,
                child: const Icon(Icons.broken_image_outlined,
                    color: AppColors.muted),
              ),
            ),
          ),
        );
      case MessageType.video:
        return _MediaBubble(
          radius: _radius,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                color: Colors.black,
                height: 200,
                width: double.infinity,
              ),
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.5),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.play_arrow_rounded,
                    color: Colors.white, size: 30),
              ),
            ],
          ),
        );
      case MessageType.postShare:
        return _PostShareCard(message: message, mine: mine);
    }
  }

  Widget _wrapper({required Widget child}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: _decoration(),
      child: child,
    );
  }
}

class _MediaBubble extends StatelessWidget {
  final Widget child;
  final BorderRadius radius;
  const _MediaBubble({required this.child, required this.radius});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: radius,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 240, minWidth: 200),
        child: child,
      ),
    );
  }
}

class _PostShareCard extends StatelessWidget {
  final MessageModel message;
  final bool mine;
  const _PostShareCard({required this.message, required this.mine});

  @override
  Widget build(BuildContext context) {
    final post = message.sharedPost;
    final missing = post == null && message.sharedPostId != null;
    final media = post?.mediaUrls.isNotEmpty == true ? post!.mediaUrls.first : null;

    return Container(
      width: 240,
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: Row(
              children: [
                const Icon(Icons.send_outlined,
                    color: AppColors.muted, size: 14),
                const SizedBox(width: 6),
                Text('Shared a post',
                    style: AppTextStyles.caption.copyWith(
                        color: AppColors.muted, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.divider),
          if (missing)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: Text('Post no longer available',
                    style: AppTextStyles.bodySmall),
              ),
            )
          else ...[
            if (media != null)
              AspectRatio(
                aspectRatio: 1.4,
                child: CachedNetworkImage(
                  imageUrl: media,
                  fit: BoxFit.cover,
                  placeholder: (_, __) =>
                      Container(color: AppColors.surface),
                  errorWidget: (_, __, ___) => Container(
                    color: AppColors.surface,
                    alignment: Alignment.center,
                    child: const Icon(Icons.image_outlined,
                        color: AppColors.muted),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '@${post?.author?.username ?? 'unknown'}',
                    style: AppTextStyles.titleMedium,
                  ),
                  if (post?.caption != null && post!.caption!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      post.caption!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.divider),
            InkWell(
              onTap: () {
                if (post != null) PostModalViewer.open(context, post);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Center(
                  child: Text(
                    'View Post →',
                    style: AppTextStyles.button.copyWith(
                      color: AppColors.primary,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReadReceipt extends StatelessWidget {
  final bool isRead;
  const _ReadReceipt({required this.isRead});

  @override
  Widget build(BuildContext context) {
    final color = isRead ? AppColors.primary : AppColors.muted;
    return Icon(
      isRead ? Icons.done_all_rounded : Icons.done_rounded,
      size: 14,
      color: color,
    );
  }
}
