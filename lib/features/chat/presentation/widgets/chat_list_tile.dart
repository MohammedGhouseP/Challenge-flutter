import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/chat_model.dart';
import '../../../../shared/models/message_model.dart';
import '../../../../shared/widgets/avatar_widget.dart';
import '../providers/chat_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class ChatListTile extends ConsumerWidget {
  final ChatModel chat;
  const ChatListTile({super.key, required this.chat});

  String _preview(MessageModel? m) {
    if (m == null) return 'Say hi 👋';
    if (m.isDeleted) return 'Message deleted';
    switch (m.type) {
      case MessageType.image:
        return '📷 Photo';
      case MessageType.video:
        return '🎬 Video';
      case MessageType.postShare:
        return '📤 Shared a post';
      case MessageType.text:
        return m.content ?? '';
    }
  }

  void _open(BuildContext context) {
    context.push('/chat/${chat.id}', extra: chat);
  }

  Future<void> _onLongPress(BuildContext context, WidgetRef ref) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      ),
      builder: (_) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(AppIcons.notifications_off_outlined,
                  color: AppColors.muted),
              title: Text('Mute', style: AppTextStyles.bodyLarge),
              onTap: () => Navigator.pop(context, 'mute'),
            ),
            ListTile(
              leading:
                  const Icon(AppIcons.delete_outline, color: AppColors.error),
              title: Text('Delete chat',
                  style:
                      AppTextStyles.bodyLarge.copyWith(color: AppColors.error)),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
    if (action == 'mute') {
      if (context.mounted) Helpers.snack(context, 'Muted (UI only).');
    } else if (action == 'delete') {
      if (!context.mounted) return;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          backgroundColor: AppColors.surface,
          title: Text('Delete chat?', style: AppTextStyles.headingSmall),
          content: Text(
            'You\'ll be removed from this conversation and stop receiving its messages.',
            style: AppTextStyles.bodyMedium,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete',
                  style: TextStyle(color: AppColors.error)),
            ),
          ],
        ),
      );
      if (confirm != true || !context.mounted) return;
      try {
        await ref.read(chatRepositoryProvider).deleteChat(chat.id);
        await ref.read(chatListProvider.notifier).refresh();
      } catch (e, stackTrace) {
        Helpers.reportError(e, stackTrace);
        if (context.mounted) {
          Helpers.snack(context, e.toString(), isError: true);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isGroup = chat.type == ChatType.group;
    final unread = chat.unreadCount;
    final hasUnread = unread > 0;
    final lastMessage = chat.lastMessage;
    final other = chat.members.isNotEmpty ? chat.members.first : null;

    final title = isGroup
        ? (chat.name ?? 'Group chat')
        : (other?.displayName ?? other?.username ?? 'Direct message');

    return InkWell(
      onTap: () => _open(context),
      onLongPress: () => _onLongPress(context, ref),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            _Avatar(chat: chat, otherMember: other),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: hasUnread
                              ? AppTextStyles.titleMedium
                              : AppTextStyles.titleSmall,
                        ),
                      ),
                      if (lastMessage != null)
                        Text(
                          Helpers.timeAgo(lastMessage.createdAt),
                          style: AppTextStyles.caption.copyWith(
                            color:
                                hasUnread ? AppColors.primary : AppColors.muted,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _preview(lastMessage),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: (hasUnread
                                  ? AppTextStyles.labelMedium
                                  : AppTextStyles.bodySmall)
                              .copyWith(
                            color: hasUnread
                                ? AppColors.onSurface
                                : AppColors.muted,
                          ),
                        ),
                      ),
                      if (hasUnread) ...[
                        const SizedBox(width: 8),
                        _UnreadBadge(count: unread),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final ChatModel chat;
  final dynamic otherMember; // UserModel?
  const _Avatar({required this.chat, this.otherMember});

  @override
  Widget build(BuildContext context) {
    if (chat.type == ChatType.group) {
      if (chat.avatarUrl != null && chat.avatarUrl!.isNotEmpty) {
        return AvatarWidget(
          avatarUrl: chat.avatarUrl,
          fallbackText: chat.name,
          size: 42,
        );
      }
      // Default group avatar: gradient with people icon + member count.
      final memberCount = chat.members.length + 1;
      return Container(
        width: 42,
        height: 42,
        decoration: const BoxDecoration(
          gradient: AppColors.primaryGradient,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Text(
          '$memberCount',
          style: AppTextStyles.titleMedium.copyWith(
            color: AppColors.white,
          ),
        ),
      );
    }
    return AvatarWidget(
      avatarUrl: otherMember?.avatarUrl as String?,
      fallbackText: otherMember?.username as String?,
      size: 42,
    );
  }
}

class _UnreadBadge extends StatelessWidget {
  final int count;
  const _UnreadBadge({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: const BoxDecoration(
        color: AppColors.primary,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        count > 99 ? '99+' : '$count',
        style: AppTextStyles.caption.copyWith(
          color: AppColors.white,
        ),
      ),
    );
  }
}
