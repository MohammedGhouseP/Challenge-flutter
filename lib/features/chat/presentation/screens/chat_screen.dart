import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shimmer/shimmer.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/chat_model.dart';
import '../../../../shared/models/message_model.dart';
import '../../../../shared/widgets/avatar_widget.dart';
import '../providers/chat_provider.dart';
import '../widgets/date_separator.dart';
import '../widgets/message_bubble.dart';
import '../widgets/message_input_bar.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class ChatScreen extends ConsumerStatefulWidget {
  final String chatId;
  final ChatModel? initialChat;

  const ChatScreen({super.key, required this.chatId, this.initialChat});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    // List is reversed: max extent = oldest messages.
    if (pos.pixels >= pos.maxScrollExtent - 200) {
      ref.read(messagesProvider(widget.chatId).notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final messages = ref.watch(messagesProvider(widget.chatId));
    final chatAsync = widget.initialChat != null
        ? AsyncValue.data(widget.initialChat)
        : ref.watch(chatDetailProvider(widget.chatId));

    ref.listen(messagesProvider(widget.chatId), (prev, next) {
      if (next.error != null && next.error != prev?.error) {
        Helpers.snack(context, next.error!, isError: true);
      }
    });

    return Scaffold(
      backgroundColor: AppColors.background,
      resizeToAvoidBottomInset: true,
      appBar: _ChatAppBar(
        chatId: widget.chatId,
        chatAsync: chatAsync,
      ),
      body: Column(
        children: [
          Expanded(
              child: _MessagesList(
            chatId: widget.chatId,
            state: messages,
            scrollController: _scrollController,
            isGroup: chatAsync.valueOrNull?.type == ChatType.group,
          )),
          MessageInputBar(chatId: widget.chatId),
        ],
      ),
    );
  }
}

class _ChatAppBar extends ConsumerWidget implements PreferredSizeWidget {
  final String chatId;
  final AsyncValue<ChatModel?> chatAsync;
  const _ChatAppBar({required this.chatId, required this.chatAsync});

  @override
  Size get preferredSize => const Size.fromHeight(60);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppBar(
      backgroundColor: AppColors.background,
      elevation: 0,
      titleSpacing: 0,
      leadingWidth: 40,
      leading: IconButton(
        icon: const Icon(AppIcons.arrow_back_rounded,
            color: AppColors.onBackground),
        onPressed: () => context.pop(),
      ),
      title: chatAsync.when(
        loading: () => Row(
          children: [
            const SizedBox(
              width: 32,
              height: 32,
              child: CircleAvatar(backgroundColor: AppColors.surfaceVariant),
            ),
            const SizedBox(width: 10),
            Text('Loading…', style: AppTextStyles.titleMedium),
          ],
        ),
        error: (_, __) => Text('Chat', style: AppTextStyles.titleMedium),
        data: (chat) {
          if (chat == null) {
            return Text('Chat', style: AppTextStyles.titleMedium);
          }
          final isGroup = chat.type == ChatType.group;
          final other = chat.members.isNotEmpty ? chat.members.first : null;
          final title = isGroup
              ? (chat.name ?? 'Group chat')
              : (other?.displayName ?? other?.username ?? 'Direct message');
          final subtitle =
              isGroup ? '${chat.members.length + 1} members' : 'Online';

          return Row(
            children: [
              if (isGroup)
                Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(
                    gradient: AppColors.primaryGradient,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(AppIcons.group_rounded,
                      color: AppColors.white, size: 18),
                )
              else
                GestureDetector(
                  onTap: other == null
                      ? null
                      : () => context.push('/profile/${other.id}'),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      AvatarWidget(
                        avatarUrl: other?.avatarUrl,
                        fallbackText: other?.username,
                        size: 36,
                      ),
                      Positioned(
                        right: -1,
                        bottom: -1,
                        child: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: AppColors.success,
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: AppColors.background, width: 1.5),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(title,
                        style: AppTextStyles.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    Text(subtitle, style: AppTextStyles.caption),
                  ],
                ),
              ),
            ],
          );
        },
      ),
      actions: chatAsync.valueOrNull?.type == ChatType.group
          ? [
              IconButton(
                icon: const Icon(AppIcons.info_outline_rounded,
                    color: AppColors.onBackground),
                onPressed: () => context.push(
                  '/chat/$chatId/group-info',
                  extra: chatAsync.valueOrNull,
                ),
              ),
            ]
          : const <Widget>[],
    );
  }
}

class _MessagesList extends StatelessWidget {
  final String chatId;
  final MessagesState state;
  final ScrollController scrollController;
  final bool isGroup;

  const _MessagesList({
    required this.chatId,
    required this.state,
    required this.scrollController,
    required this.isGroup,
  });

  @override
  Widget build(BuildContext context) {
    if (state.isLoading && state.messages.isEmpty) {
      return const _MessagesSkeleton();
    }
    if (state.messages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.threeXl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(AppIcons.forum_outlined,
                  color: AppColors.textTertiary, size: 56),
              const SizedBox(height: AppSpacing.lg),
              Text('No messages yet', style: AppTextStyles.headingSmall),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Say something to start the conversation.',
                textAlign: TextAlign.center,
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // state.messages is newest-first. With `reverse: true` the newest renders
    // at the bottom of the screen, which is the natural chat order.
    return ListView.builder(
      controller: scrollController,
      reverse: true,
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      itemCount: state.messages.length + (state.isLoadingMore ? 1 : 0),
      itemBuilder: (_, i) {
        if (i == state.messages.length) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                ),
              ),
            ),
          );
        }

        final msg = state.messages[i];
        // i+1 is the message ABOVE this one in the on-screen order (older).
        final older =
            i + 1 < state.messages.length ? state.messages[i + 1] : null;
        final dayChanged =
            older == null || !_sameDay(older.createdAt, msg.createdAt);
        final senderChanged = older == null || older.senderId != msg.senderId;

        return Column(
          children: [
            if (dayChanged) DateSeparator(date: msg.createdAt),
            MessageBubble(
              message: msg,
              isGroup: isGroup,
              showSenderName: isGroup && senderChanged,
              showAvatar: isGroup && _shouldShowAvatar(state.messages, i),
              firstInGroup: senderChanged,
            ),
          ],
        );
      },
    );
  }

  /// In the reversed list, the AVATAR should sit on the bottommost (newest)
  /// message of a consecutive run from the same sender — that's the message
  /// where the sender on the NEXT older index differs.
  bool _shouldShowAvatar(List<MessageModel> messages, int i) {
    if (i == 0) return true;
    return messages[i - 1].senderId != messages[i].senderId;
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

class _MessagesSkeleton extends StatelessWidget {
  const _MessagesSkeleton();

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      // Highlight must be lighter than the base so the sweep glides.
      baseColor: AppColors.backgroundTertiary,
      highlightColor: AppColors.surfaceElevated,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: List.generate(8, (i) {
          final mine = i.isEven;
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Align(
              alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: 180 + (i % 3) * 30.0,
                height: 36,
                decoration: const BoxDecoration(
                  color: AppColors.surfaceVariant,
                  borderRadius: AppRadii.extraLarge,
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}
