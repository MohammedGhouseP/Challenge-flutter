import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shimmer/shimmer.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../shared/models/chat_model.dart';
import '../providers/chat_provider.dart';
import '../widgets/chat_list_tile.dart';
import '../widgets/new_chat_sheet.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class ChatListScreen extends ConsumerStatefulWidget {
  const ChatListScreen({super.key});

  @override
  ConsumerState<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends ConsumerState<ChatListScreen> {
  final _searchController = TextEditingController();
  String _filter = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matches(ChatModel chat) {
    final q = _filter.trim().toLowerCase();
    if (q.isEmpty) return true;
    if (chat.name != null && chat.name!.toLowerCase().contains(q)) return true;
    for (final m in chat.members) {
      if (m.username.toLowerCase().contains(q)) return true;
      if (m.displayName?.toLowerCase().contains(q) ?? false) return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(chatListProvider);
    final all = state.chats;
    final visible = all.where(_matches).toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        title: Text('Messages', style: AppTextStyles.headingMedium),
        actions: [
          IconButton(
            onPressed: () => NewChatSheet.show(context),
            icon:
                const Icon(AppIcons.edit_square, color: AppColors.onBackground),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        backgroundColor: AppColors.surface,
        onRefresh: () => ref.read(chatListProvider.notifier).refresh(),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
              child: TextField(
                controller: _searchController,
                onChanged: (v) => setState(() => _filter = v),
                cursorColor: AppColors.primary,
                style: AppTextStyles.bodyMedium,
                decoration: InputDecoration(
                  hintText: 'Search messages',
                  hintStyle:
                      AppTextStyles.bodyMedium.copyWith(color: AppColors.muted),
                  prefixIcon: const Icon(AppIcons.search_rounded,
                      color: AppColors.muted),
                  filled: true,
                  fillColor: AppColors.surfaceVariant,
                  contentPadding:
                      const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            Expanded(child: _Body(state: state, visible: visible)),
          ],
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  final ChatListState state;
  final List<ChatModel> visible;
  const _Body({required this.state, required this.visible});

  @override
  Widget build(BuildContext context) {
    if (state.isLoading && state.chats.isEmpty) {
      return const _ChatListSkeleton();
    }
    if (state.chats.isEmpty) {
      return _Empty(
        onCompose: () => NewChatSheet.show(context),
      );
    }
    if (visible.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text('No matches', style: AppTextStyles.bodyMedium),
        ),
      );
    }
    return ListView.separated(
      itemCount: visible.length,
      separatorBuilder: (_, __) =>
          const Divider(height: 1, color: AppColors.divider, indent: 70),
      itemBuilder: (_, i) => ChatListTile(chat: visible[i]),
    );
  }
}

class _Empty extends StatelessWidget {
  final VoidCallback onCompose;
  const _Empty({required this.onCompose});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      children: [
        const SizedBox(height: 40),
        const Icon(AppIcons.forum_outlined, color: AppColors.muted, size: 72),
        const SizedBox(height: 16),
        Text(
          'No messages yet.',
          textAlign: TextAlign.center,
          style: AppTextStyles.headingSmall,
        ),
        const SizedBox(height: 6),
        Text(
          'Start a conversation with someone you follow.',
          textAlign: TextAlign.center,
          style: AppTextStyles.bodyMedium,
        ),
        const SizedBox(height: 20),
        Center(
          child: Material(
            color: AppColors.transparent,
            child: InkWell(
              onTap: onCompose,
              borderRadius: BorderRadius.circular(14),
              child: Ink(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text('New message',
                    style:
                        AppTextStyles.button.copyWith(color: AppColors.white)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ChatListSkeleton extends StatelessWidget {
  const _ChatListSkeleton();

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: AppColors.surfaceVariant,
      highlightColor: AppColors.backgroundTertiary,
      child: ListView.builder(
        itemCount: 8,
        itemBuilder: (_, i) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: const BoxDecoration(
                  color: AppColors.surfaceVariant,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 140,
                      height: 12,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      height: 10,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
