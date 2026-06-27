import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../shared/models/user_model.dart';
import '../../../../shared/widgets/avatar_widget.dart';
import '../../../profile/presentation/providers/profile_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class UserSearchSheet extends ConsumerStatefulWidget {
  final List<UserModel> selected;
  final int maxUsers;

  const UserSearchSheet({
    super.key,
    required this.selected,
    this.maxUsers = 10,
  });

  static Future<List<UserModel>?> show(
    BuildContext context, {
    required List<UserModel> selected,
    int maxUsers = 10,
  }) {
    return showModalBottomSheet<List<UserModel>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      ),
      builder: (_) => UserSearchSheet(
        selected: selected,
        maxUsers: maxUsers,
      ),
    );
  }

  @override
  ConsumerState<UserSearchSheet> createState() => _UserSearchSheetState();
}

class _UserSearchSheetState extends ConsumerState<UserSearchSheet> {
  final _query = TextEditingController();
  Timer? _debounce;
  List<UserModel> _selected = const [];
  List<UserModel> _results = const [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _selected = [...widget.selected];
    _query.addListener(_onQueryChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query
      ..removeListener(_onQueryChanged)
      ..dispose();
    super.dispose();
  }

  void _onQueryChanged() {
    _debounce?.cancel();
    final value = _query.text.trim();
    if (value.isEmpty) {
      setState(() => _results = const []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () {
      _search(value);
    });
  }

  Future<void> _search(String query) async {
    setState(() => _loading = true);
    try {
      final results =
          await ref.read(profileRepositoryProvider).searchUsers(query);
      if (!mounted || _query.text.trim() != query) return;
      setState(() {
        _results = results;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toggle(UserModel user) {
    final exists = _selected.any((item) => item.id == user.id);
    if (exists) {
      setState(() {
        _selected = _selected.where((item) => item.id != user.id).toList();
      });
      return;
    }
    if (_selected.length >= widget.maxUsers) return;
    setState(() => _selected = [..._selected, user]);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 12, 16, bottom + 16),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.72,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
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
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Tag people',
                      style: AppTextStyles.headingSmall,
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context, _selected),
                    child: Text('Done', style: AppTextStyles.link),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _query,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Search username or name',
                  prefixIcon: Icon(AppIcons.search_rounded),
                ),
              ),
              if (_selected.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final user in _selected)
                      InputChip(
                        avatar: AvatarWidget(
                          avatarUrl: user.avatarUrl,
                          fallbackText: user.username,
                          size: 24,
                        ),
                        label: Text('@${user.username}'),
                        onDeleted: () => _toggle(user),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _results.isEmpty
                        ? Center(
                            child: Text(
                              _query.text.trim().isEmpty
                                  ? 'Search people to tag'
                                  : 'No users found',
                              style: AppTextStyles.bodyMedium,
                            ),
                          )
                        : ListView.builder(
                            itemCount: _results.length,
                            itemBuilder: (_, index) {
                              final user = _results[index];
                              final selected =
                                  _selected.any((item) => item.id == user.id);
                              return ListTile(
                                onTap: () => _toggle(user),
                                leading: AvatarWidget(
                                  avatarUrl: user.avatarUrl,
                                  fallbackText: user.username,
                                  size: 40,
                                ),
                                title: Text('@${user.username}'),
                                subtitle: user.displayName == null
                                    ? null
                                    : Text(user.displayName!),
                                trailing: Icon(
                                  selected
                                      ? AppIcons.check_circle_rounded
                                      : AppIcons.add_circle_outline_rounded,
                                  color: selected
                                      ? AppColors.primary
                                      : AppColors.muted,
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
