import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/chat_model.dart';
import '../../../../shared/models/message_model.dart';
import '../../../../shared/models/post_model.dart';
import '../../../../shared/widgets/avatar_widget.dart';
import '../../../chat/presentation/providers/chat_provider.dart';
import '../../../create/presentation/widgets/create_type_sheet.dart';
import '../providers/home_provider.dart';
import 'send_as_challenge_dialog.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class ShareBottomSheet extends ConsumerWidget {
  final PostModel post;
  const ShareBottomSheet({super.key, required this.post});

  Future<void> _share(WidgetRef ref) async {
    try {
      await ref
          .read(homeRepositoryProvider)
          .sharePost(postId: post.id, postOwnerId: post.userId);
      ref.read(feedPostsProvider.notifier).patchCounts(
            post.id,
            shares: post.sharesCount + 1,
          );
    } catch (_) {
      // Best effort.
    }
  }

  void _copyLink(BuildContext context) {
    Clipboard.setData(ClipboardData(text: _postLink(post.id)));
    Helpers.snack(context, 'Link copied!');
  }

  Future<void> _nativeShare(BuildContext context, WidgetRef ref) async {
    await _share(ref);
    final username = post.author?.username ?? 'someone';
    await SharePlus.instance.share(
      ShareParams(
        text: 'Check this out: ${_postLink(post.id)}',
        subject: '@$username posted on DareDrop',
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DraggableScrollableSheet(
      initialChildSize: 0.55,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
          ),
          child: ListView(
            controller: scrollController,
            padding: EdgeInsets.zero,
            children: [
              const SizedBox(height: 8),
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text('Share', style: AppTextStyles.headingSmall),
              ),
              const _SectionLabel('Send to chat'),
              _ChatRow(post: post, onShareLogged: () => _share(ref)),
              const SizedBox(height: 8),
              const _SectionLabel('Other options'),
              _OptionTile(
                icon: AppIcons.link_rounded,
                label: 'Copy link',
                onTap: () {
                  _copyLink(context);
                  _share(ref);
                  Navigator.pop(context);
                },
              ),
              _OptionTile(
                icon: AppIcons.ios_share_rounded,
                label: 'Share to...',
                onTap: () async {
                  Navigator.pop(context);
                  await _nativeShare(context, ref);
                },
              ),
              _OptionTile(
                icon: AppIcons.format_quote_rounded,
                label: 'Quote post',
                onTap: () {
                  Navigator.pop(context);
                  context.push(
                    '/post-creation',
                    extra: PostCreationArgs(
                      type: PostType.post,
                      quotedPost: post,
                    ),
                  );
                },
              ),
              if (post.type == PostType.post)
                _OptionTile(
                  icon: AppIcons.emoji_events_rounded,
                  label: 'Send as Challenge',
                  iconColor: AppColors.secondary,
                  onTap: () {
                    Navigator.pop(context);
                    showDialog<void>(
                      context: context,
                      builder: (_) => SendAsChallengeDialog(originalPost: post),
                    );
                  },
                ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }
}

String _postLink(String postId) => 'daredrop://post/$postId';

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Text(text, style: AppTextStyles.bodySmall),
    );
  }
}

class _OptionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? iconColor;

  const _OptionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.iconColor,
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
        child: Icon(icon, color: iconColor ?? AppColors.onSurface, size: 22),
      ),
      title: Text(label, style: AppTextStyles.bodyLarge),
    );
  }
}

class _ChatRow extends ConsumerWidget {
  final PostModel post;
  final VoidCallback onShareLogged;
  const _ChatRow({required this.post, required this.onShareLogged});

  Future<void> _sendToChat(
      BuildContext context, WidgetRef ref, ChatModel chat) async {
    try {
      await ref.read(chatRepositoryProvider).sendMessage(
            chatId: chat.id,
            type: MessageType.postShare,
            sharedPostId: post.id,
          );
      onShareLogged();
      if (!context.mounted) return;
      Navigator.pop(context);
      final label = chat.type == ChatType.group
          ? (chat.name ?? 'group')
          : (chat.members.isNotEmpty
              ? '@${chat.members.first.username}'
              : 'chat');
      Helpers.snack(context, 'Sent to $label!');
      ref.read(chatListProvider.notifier).refresh();
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (context.mounted) {
        Helpers.snack(context, e.toString(), isError: true);
      }
    }
  }

  void _openFullList(BuildContext context) {
    Navigator.pop(context);
    context.go('/chat');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chats = ref.watch(chatListProvider).chats;
    final recent = chats.take(8).toList();

    return SizedBox(
      height: 96,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          for (final chat in recent)
            _ChatChip(
              label: _labelFor(chat),
              avatarUrl: _avatarFor(chat),
              groupFallback: chat.type == ChatType.group,
              onTap: () => _sendToChat(context, ref, chat),
            ),
          _ChatChip(
            icon: AppIcons.chat_bubble_outline_rounded,
            label: recent.isEmpty ? 'Open chats' : 'More',
            onTap: () => _openFullList(context),
          ),
        ],
      ),
    );
  }

  String _labelFor(ChatModel c) {
    if (c.type == ChatType.group) return c.name ?? 'group';
    return c.members.isNotEmpty ? '@${c.members.first.username}' : 'chat';
  }

  String? _avatarFor(ChatModel c) {
    if (c.type == ChatType.group) return c.avatarUrl;
    return c.members.isNotEmpty ? c.members.first.avatarUrl : null;
  }
}

class _ChatChip extends StatelessWidget {
  final IconData? icon;
  final String label;
  final String? avatarUrl;
  final bool groupFallback;
  final VoidCallback onTap;

  const _ChatChip({
    this.icon,
    required this.label,
    this.avatarUrl,
    this.groupFallback = false,
    required this.onTap,
  });

  Widget _leading() {
    if (icon != null) {
      return Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.border, width: 1),
        ),
        child: Icon(icon, color: AppColors.onSurface),
      );
    }
    if (groupFallback && (avatarUrl == null || avatarUrl!.isEmpty)) {
      return Container(
        width: 56,
        height: 56,
        decoration: const BoxDecoration(
          gradient: AppColors.primaryGradient,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: const Icon(AppIcons.group_rounded, color: AppColors.white),
      );
    }
    return AvatarWidget(
      avatarUrl: avatarUrl,
      fallbackText: label,
      size: 56,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 14),
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: 64,
          child: Column(
            children: [
              _leading(),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
