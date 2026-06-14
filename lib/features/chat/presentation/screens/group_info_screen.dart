import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/supabase/supabase_client.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/chat_model.dart';
import '../../../../shared/models/user_model.dart';
import '../../../../shared/widgets/avatar_widget.dart';
import '../providers/chat_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class GroupInfoScreen extends ConsumerWidget {
  final String chatId;
  final ChatModel? initialChat;

  const GroupInfoScreen({super.key, required this.chatId, this.initialChat});

  Future<void> _editName(
      BuildContext context, WidgetRef ref, String? current) async {
    final controller = TextEditingController(text: current ?? '');
    final next = await showDialog<String?>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Group name', style: AppTextStyles.headingSmall),
        content: TextField(
          controller: controller,
          autofocus: true,
          cursorColor: AppColors.primary,
          decoration: const InputDecoration(hintText: 'e.g. Lunch crew'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, null),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (next == null || next.isEmpty || !context.mounted) return;
    try {
      await ref
          .read(chatRepositoryProvider)
          .updateGroupChat(chatId: chatId, name: next);
      ref.invalidate(chatDetailProvider(chatId));
      ref.read(chatListProvider.notifier).refresh();
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (context.mounted) Helpers.snack(context, e.toString(), isError: true);
    }
  }

  Future<void> _editPhoto(BuildContext context, WidgetRef ref) async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      imageQuality: 85,
    );
    if (picked == null || !context.mounted) return;
    try {
      final repo = ref.read(chatRepositoryProvider);
      final url = await repo.uploadGroupPhoto(chatId, picked);
      await repo.updateGroupChat(chatId: chatId, avatarUrl: url);
      ref.invalidate(chatDetailProvider(chatId));
      ref.read(chatListProvider.notifier).refresh();
      if (context.mounted) Helpers.snack(context, 'Group photo updated');
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (context.mounted) Helpers.snack(context, e.toString(), isError: true);
    }
  }

  Future<void> _addMember(BuildContext context, WidgetRef ref) async {
    final user = await _userPickerSheet(context, ref);
    if (user == null || !context.mounted) return;
    try {
      await ref.read(chatRepositoryProvider).addMemberToGroup(chatId, user.id);
      ref.invalidate(chatDetailProvider(chatId));
      ref.invalidate(chatMembersProvider(chatId));
      ref.read(chatListProvider.notifier).refresh();
      if (context.mounted) Helpers.snack(context, 'Added @${user.username}');
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (context.mounted) Helpers.snack(context, e.toString(), isError: true);
    }
  }

  Future<UserModel?> _userPickerSheet(BuildContext context, WidgetRef ref) {
    final searchController = TextEditingController();
    return showModalBottomSheet<UserModel?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.7,
          minChildSize: 0.4,
          maxChildSize: 0.95,
          expand: false,
          builder: (_, scrollController) => Consumer(
            builder: (_, ref, __) {
              final search = ref.watch(userSearchProvider);
              final notifier = ref.read(userSearchProvider.notifier);
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: TextField(
                      controller: searchController,
                      autofocus: true,
                      cursorColor: AppColors.primary,
                      onChanged: notifier.onQueryChanged,
                      decoration: InputDecoration(
                        hintText: 'Search by username',
                        hintStyle: AppTextStyles.bodyMedium
                            .copyWith(color: AppColors.muted),
                        prefixIcon: const Icon(AppIcons.search_rounded,
                            color: AppColors.muted),
                        filled: true,
                        fillColor: AppColors.surfaceVariant,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: search.results.isEmpty
                        ? Center(
                            child: Text(
                              search.query.isEmpty
                                  ? 'Search for someone to add'
                                  : 'No matches',
                              style: AppTextStyles.bodyMedium,
                            ),
                          )
                        : ListView.builder(
                            controller: scrollController,
                            itemCount: search.results.length,
                            itemBuilder: (_, i) {
                              final u = search.results[i];
                              return ListTile(
                                onTap: () => Navigator.pop(sheetCtx, u),
                                leading: AvatarWidget(
                                  avatarUrl: u.avatarUrl,
                                  fallbackText: u.username,
                                  size: 40,
                                ),
                                title: Text('@${u.username}',
                                    style: AppTextStyles.titleMedium),
                                subtitle: u.displayName == null
                                    ? null
                                    : Text(u.displayName!,
                                        style: AppTextStyles.bodySmall),
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  Future<void> _removeMember(
      BuildContext context, WidgetRef ref, UserModel u) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        title:
            Text('Remove @${u.username}?', style: AppTextStyles.headingSmall),
        content: Text('They\'ll lose access to this conversation.',
            style: AppTextStyles.bodyMedium),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child:
                const Text('Remove', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (confirm != true || !context.mounted) return;
    try {
      await ref
          .read(chatRepositoryProvider)
          .removeMemberFromGroup(chatId, u.id);
      ref.invalidate(chatDetailProvider(chatId));
      ref.invalidate(chatMembersProvider(chatId));
      ref.read(chatListProvider.notifier).refresh();
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (context.mounted) Helpers.snack(context, e.toString(), isError: true);
    }
  }

  Future<void> _leave(BuildContext context, WidgetRef ref) async {
    final me = SupabaseService.currentUserId;
    if (me == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Leave group?', style: AppTextStyles.headingSmall),
        content: Text(
          'You won\'t receive new messages from this group.',
          style: AppTextStyles.bodyMedium,
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child:
                const Text('Leave', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (confirm != true || !context.mounted) return;
    try {
      await ref.read(chatRepositoryProvider).removeMemberFromGroup(chatId, me);
      ref.read(chatListProvider.notifier).refresh();
      if (context.mounted) context.go('/chat');
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (context.mounted) Helpers.snack(context, e.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final initial = initialChat;
    final chatAsync = initial != null
        ? AsyncValue.data(initial)
        : ref.watch(chatDetailProvider(chatId));
    final membersAsync = ref.watch(chatMembersProvider(chatId));
    final meId = SupabaseService.currentUserId;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(AppIcons.arrow_back_rounded,
              color: AppColors.onBackground),
          onPressed: () => context.pop(),
        ),
        title: Text('Group info', style: AppTextStyles.headingSmall),
        actions: [
          IconButton(
            icon: const Icon(AppIcons.edit_outlined,
                color: AppColors.onBackground),
            onPressed: () => _editName(
              context,
              ref,
              chatAsync.valueOrNull?.name,
            ),
          ),
        ],
      ),
      body: chatAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
          ),
        ),
        error: (e, _) => Center(
          child: Text(e.toString(), style: AppTextStyles.bodyMedium),
        ),
        data: (chat) {
          if (chat == null) {
            return Center(
              child: Text('Chat not found', style: AppTextStyles.bodyMedium),
            );
          }
          return ListView(
            padding: const EdgeInsets.symmetric(vertical: 16),
            children: [
              _Hero(
                chat: chat,
                onEditName: () => _editName(context, ref, chat.name),
                onEditPhoto: () => _editPhoto(context, ref),
              ),
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('Members', style: AppTextStyles.titleLarge),
                    ),
                    IconButton(
                      onPressed: () => _addMember(context, ref),
                      icon: const Icon(AppIcons.person_add_alt_rounded,
                          color: AppColors.primary),
                    ),
                  ],
                ),
              ),
              membersAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: CircularProgressIndicator(
                      valueColor:
                          AlwaysStoppedAnimation<Color>(AppColors.primary),
                    ),
                  ),
                ),
                error: (e, _) => Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(e.toString(), style: AppTextStyles.bodyMedium),
                ),
                data: (members) => Column(
                  children: [
                    for (final m in members)
                      _MemberTile(
                        user: m,
                        isAdmin: m.id == chat.createdBy,
                        isMe: m.id == meId,
                        canManage: chat.createdBy == meId && m.id != meId,
                        onRemove: () => _removeMember(context, ref, m),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text('Danger zone', style: AppTextStyles.titleLarge),
              ),
              const SizedBox(height: 8),
              ListTile(
                onTap: () => _leave(context, ref),
                leading:
                    const Icon(AppIcons.logout_rounded, color: AppColors.error),
                title: Text(
                  'Leave group',
                  style:
                      AppTextStyles.bodyLarge.copyWith(color: AppColors.error),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  final ChatModel chat;
  final VoidCallback onEditName;
  final VoidCallback onEditPhoto;
  const _Hero({
    required this.chat,
    required this.onEditName,
    required this.onEditPhoto,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Stack(
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: const BoxDecoration(
                gradient: AppColors.primaryGradient,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: chat.avatarUrl == null
                  ? const Icon(AppIcons.group_rounded,
                      color: AppColors.white, size: 44)
                  : ClipOval(
                      child: SizedBox(
                        width: 96,
                        height: 96,
                        child: Image.network(
                          chat.avatarUrl!,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
            ),
            Positioned(
              right: 0,
              bottom: 0,
              child: Material(
                color: AppColors.primary,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onEditPhoto,
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(AppIcons.photo_camera_rounded,
                        color: AppColors.white, size: 16),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        GestureDetector(
          onTap: onEditName,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                chat.name ?? 'Untitled group',
                style: AppTextStyles.headingMedium,
              ),
              const SizedBox(width: 6),
              const Icon(AppIcons.edit_outlined,
                  color: AppColors.muted, size: 16),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${chat.members.length + 1} members',
          style: AppTextStyles.bodySmall,
        ),
      ],
    );
  }
}

class _MemberTile extends StatelessWidget {
  final UserModel user;
  final bool isAdmin;
  final bool isMe;
  final bool canManage;
  final VoidCallback onRemove;

  const _MemberTile({
    required this.user,
    required this.isAdmin,
    required this.isMe,
    required this.canManage,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onLongPress: canManage ? onRemove : null,
      leading: AvatarWidget(
        avatarUrl: user.avatarUrl,
        fallbackText: user.username,
        size: 40,
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              isMe ? '@${user.username} (you)' : '@${user.username}',
              style: AppTextStyles.titleMedium,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (isAdmin) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'Admin',
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ],
      ),
      subtitle: user.displayName == null
          ? null
          : Text(user.displayName!, style: AppTextStyles.bodySmall),
    );
  }
}
