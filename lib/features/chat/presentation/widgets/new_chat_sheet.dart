import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/user_model.dart';
import '../../../../shared/widgets/avatar_widget.dart';
import '../providers/chat_provider.dart';
import 'user_search_tile.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class NewChatSheet extends ConsumerStatefulWidget {
  const NewChatSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (_, controller) => const NewChatSheet(),
      ),
    );
  }

  @override
  ConsumerState<NewChatSheet> createState() => _NewChatSheetState();
}

enum _Mode { direct, groupMembers, groupDetails }

class _NewChatSheetState extends ConsumerState<NewChatSheet> {
  _Mode _mode = _Mode.direct;
  final _searchController = TextEditingController();
  final _groupNameController = TextEditingController();
  final Set<String> _selectedIds = {};
  final Map<String, UserModel> _selected = {};
  bool _creating = false;

  @override
  void dispose() {
    _searchController.dispose();
    _groupNameController.dispose();
    super.dispose();
  }

  Future<void> _openDirect(UserModel other) async {
    try {
      final chatId = await ref
          .read(chatRepositoryProvider)
          .fetchOrCreateDirectChat(other.id);
      if (!mounted) return;
      ref.read(chatListProvider.notifier).refresh();
      Navigator.pop(context);
      context.push('/chat/$chatId');
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (mounted) Helpers.snack(context, e.toString(), isError: true);
    }
  }

  void _toggleSelect(UserModel u) {
    setState(() {
      if (_selectedIds.contains(u.id)) {
        _selectedIds.remove(u.id);
        _selected.remove(u.id);
      } else {
        _selectedIds.add(u.id);
        _selected[u.id] = u;
      }
    });
  }

  Future<void> _createGroup() async {
    if (_creating) return;
    if (_groupNameController.text.trim().isEmpty) {
      Helpers.snack(context, 'Give your group a name.', isError: true);
      return;
    }
    if (_selected.isEmpty) {
      Helpers.snack(context, 'Add at least one member.', isError: true);
      return;
    }
    setState(() => _creating = true);
    try {
      final chatId = await ref.read(chatRepositoryProvider).createGroupChat(
            name: _groupNameController.text,
            memberIds: _selectedIds.toList(),
          );
      if (!mounted) return;
      ref.read(chatListProvider.notifier).refresh();
      Navigator.pop(context);
      context.push('/chat/$chatId');
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (mounted) Helpers.snack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Header(
              mode: _mode,
              onModeChange: (m) => setState(() => _mode = m),
              onCreateGroup: _createGroup,
              creating: _creating,
              canProceed: _selectedIds.isNotEmpty,
            ),
            if (_mode == _Mode.groupDetails)
              _GroupDetails(
                groupNameController: _groupNameController,
                members: _selected.values.toList(),
              )
            else
              _SearchAndResults(
                controller: _searchController,
                groupMode: _mode == _Mode.groupMembers,
                selectedIds: _selectedIds,
                onTapUser: (u) =>
                    _mode == _Mode.direct ? _openDirect(u) : _toggleSelect(u),
              ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final _Mode mode;
  final ValueChanged<_Mode> onModeChange;
  final VoidCallback onCreateGroup;
  final bool creating;
  final bool canProceed;

  const _Header({
    required this.mode,
    required this.onModeChange,
    required this.onCreateGroup,
    required this.creating,
    required this.canProceed,
  });

  @override
  Widget build(BuildContext context) {
    final title = switch (mode) {
      _Mode.direct => 'New message',
      _Mode.groupMembers => 'New group',
      _Mode.groupDetails => 'Group details',
    };

    final Widget trailing = switch (mode) {
      _Mode.direct => TextButton(
          onPressed: () => onModeChange(_Mode.groupMembers),
          child: Text('New group', style: AppTextStyles.link),
        ),
      _Mode.groupMembers => TextButton(
          onPressed: canProceed ? () => onModeChange(_Mode.groupDetails) : null,
          child: Text(
            'Next',
            style: AppTextStyles.link.copyWith(
              color: canProceed ? AppColors.primary : AppColors.muted,
            ),
          ),
        ),
      _Mode.groupDetails => TextButton(
          onPressed: creating ? null : onCreateGroup,
          child: creating
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor:
                        AlwaysStoppedAnimation<Color>(AppColors.primary),
                  ),
                )
              : Text('Create', style: AppTextStyles.link),
        ),
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(AppIcons.close_rounded, color: AppColors.muted),
            onPressed: () {
              if (mode == _Mode.groupDetails) {
                onModeChange(_Mode.groupMembers);
              } else if (mode == _Mode.groupMembers) {
                onModeChange(_Mode.direct);
              } else {
                Navigator.pop(context);
              }
            },
          ),
          Expanded(
            child: Text(title,
                style: AppTextStyles.headingSmall, textAlign: TextAlign.center),
          ),
          trailing,
        ],
      ),
    );
  }
}

class _SearchAndResults extends ConsumerWidget {
  final TextEditingController controller;
  final bool groupMode;
  final Set<String> selectedIds;
  final ValueChanged<UserModel> onTapUser;

  const _SearchAndResults({
    required this.controller,
    required this.groupMode,
    required this.selectedIds,
    required this.onTapUser,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final search = ref.watch(userSearchProvider);
    final notifier = ref.read(userSearchProvider.notifier);

    return Flexible(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: controller,
              autofocus: true,
              cursorColor: AppColors.primary,
              onChanged: notifier.onQueryChanged,
              decoration: InputDecoration(
                hintText: 'Search by username',
                hintStyle:
                    AppTextStyles.bodyMedium.copyWith(color: AppColors.muted),
                prefixIcon:
                    const Icon(AppIcons.search_rounded, color: AppColors.muted),
                filled: true,
                fillColor: AppColors.surfaceVariant,
                contentPadding:
                    const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          if (groupMode && selectedIds.isNotEmpty)
            _SelectedChips(selectedIds: selectedIds),
          Expanded(
            child: search.isLoading
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: CircularProgressIndicator(
                        valueColor:
                            AlwaysStoppedAnimation<Color>(AppColors.primary),
                      ),
                    ),
                  )
                : search.query.isEmpty
                    ? const _Hint()
                    : search.results.isEmpty
                        ? Center(
                            child: Text(
                              "No matches for '${search.query}'",
                              style: AppTextStyles.bodyMedium,
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.only(bottom: 16),
                            itemCount: search.results.length,
                            itemBuilder: (_, i) {
                              final u = search.results[i];
                              return UserSearchTile(
                                user: u,
                                onTap: () => onTapUser(u),
                                selected: groupMode
                                    ? selectedIds.contains(u.id)
                                    : null,
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(AppIcons.search_rounded,
                color: AppColors.muted, size: 48),
            const SizedBox(height: 12),
            Text(
              'Find someone to chat with',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _SelectedChips extends ConsumerWidget {
  final Set<String> selectedIds;
  const _SelectedChips({required this.selectedIds});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final results = ref.watch(userSearchProvider).results;
    final selected = results.where((u) => selectedIds.contains(u.id)).toList();
    if (selected.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: 78,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        itemCount: selected.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final u = selected[i];
          return SizedBox(
            width: 60,
            child: Column(
              children: [
                AvatarWidget(
                  avatarUrl: u.avatarUrl,
                  fallbackText: u.username,
                  size: 48,
                ),
                const SizedBox(height: 4),
                Text(
                  '@${u.username}',
                  style: AppTextStyles.caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _GroupDetails extends StatelessWidget {
  final TextEditingController groupNameController;
  final List<UserModel> members;
  const _GroupDetails({
    required this.groupNameController,
    required this.members,
  });

  @override
  Widget build(BuildContext context) {
    return Flexible(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        shrinkWrap: true,
        children: [
          Center(
            child: Container(
              width: 80,
              height: 80,
              decoration: const BoxDecoration(
                gradient: AppColors.primaryGradient,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: const Icon(AppIcons.group_rounded,
                  color: AppColors.white, size: 36),
            ),
          ),
          const SizedBox(height: 16),
          Text('Group name', style: AppTextStyles.titleMedium),
          const SizedBox(height: 8),
          TextField(
            controller: groupNameController,
            autofocus: true,
            cursorColor: AppColors.primary,
            decoration: InputDecoration(
              hintText: 'e.g. Movie Club',
              hintStyle:
                  AppTextStyles.bodyMedium.copyWith(color: AppColors.muted),
              filled: true,
              fillColor: AppColors.surfaceVariant,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text('${members.length} members', style: AppTextStyles.titleMedium),
          const SizedBox(height: 8),
          ...members.map(
            (u) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  AvatarWidget(
                    avatarUrl: u.avatarUrl,
                    fallbackText: u.username,
                    size: 32,
                  ),
                  const SizedBox(width: 10),
                  Text('@${u.username}', style: AppTextStyles.bodyLarge),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
