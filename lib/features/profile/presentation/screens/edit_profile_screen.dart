import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/supabase/supabase_client.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../core/utils/validators.dart';
import '../../../../shared/models/user_model.dart';
import '../../../../shared/widgets/avatar_widget.dart';
import '../../../../shared/widgets/xfile_image_preview.dart';
import '../providers/profile_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

enum _UsernameCheck { idle, loading, available, taken, invalid }

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _picker = ImagePicker();
  final _displayNameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _bioController = TextEditingController();
  final _websiteController = TextEditingController();

  XFile? _newAvatar;
  bool _removeAvatar = false;
  bool _isPrivate = false;
  bool _saving = false;
  bool _initialized = false;

  Timer? _usernameDebounce;
  _UsernameCheck _usernameStatus = _UsernameCheck.idle;
  late String _originalUsername;
  late String _originalDisplayName;
  late String _originalBio;
  late String _originalWebsite;
  late bool _originalPrivate;

  @override
  void dispose() {
    _usernameDebounce?.cancel();
    _displayNameController.dispose();
    _usernameController.dispose();
    _bioController.dispose();
    _websiteController.dispose();
    super.dispose();
  }

  void _hydrate(UserModel user) {
    _displayNameController.text = user.displayName ?? '';
    _usernameController.text = user.username;
    _bioController.text = user.bio ?? '';
    _websiteController.text = user.websiteUrl ?? '';
    _isPrivate = user.isPrivate;
    _originalUsername = user.username;
    _originalDisplayName = user.displayName ?? '';
    _originalBio = user.bio ?? '';
    _originalWebsite = user.websiteUrl ?? '';
    _originalPrivate = user.isPrivate;
    _initialized = true;
  }

  bool get _hasChanges {
    if (_newAvatar != null || _removeAvatar) return true;
    if (_displayNameController.text.trim() != _originalDisplayName) return true;
    if (_usernameController.text.trim() != _originalUsername) return true;
    if (_bioController.text.trim() != _originalBio) return true;
    if (_websiteController.text.trim() != _originalWebsite) return true;
    if (_isPrivate != _originalPrivate) return true;
    return false;
  }

  bool get _canSave {
    if (!_hasChanges) return false;
    if (_saving) return false;
    final usernameError = Validators.username(_usernameController.text);
    if (usernameError != null) return false;
    if (_usernameController.text.trim() != _originalUsername &&
        _usernameStatus != _UsernameCheck.available) {
      return false;
    }
    return true;
  }

  void _onUsernameChanged(String value) {
    _usernameDebounce?.cancel();
    final trimmed = value.trim();
    if (trimmed == _originalUsername) {
      setState(() => _usernameStatus = _UsernameCheck.idle);
      return;
    }
    final err = Validators.username(trimmed);
    if (err != null) {
      setState(() => _usernameStatus = _UsernameCheck.invalid);
      return;
    }
    setState(() => _usernameStatus = _UsernameCheck.loading);
    _usernameDebounce = Timer(const Duration(milliseconds: 500), () async {
      final me = SupabaseService.currentUserId;
      if (me == null) return;
      try {
        final available = await ref
            .read(profileRepositoryProvider)
            .isUsernameAvailable(trimmed, currentUserId: me);
        if (!mounted || _usernameController.text.trim() != trimmed) return;
        setState(() => _usernameStatus =
            available ? _UsernameCheck.available : _UsernameCheck.taken);
      } catch (_) {
        if (mounted) setState(() => _usernameStatus = _UsernameCheck.idle);
      }
    });
  }

  Future<void> _pickAvatar() async {
    final source = await showModalBottomSheet<String?>(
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
            ListTile(
              leading: const Icon(AppIcons.photo_camera_outlined,
                  color: AppColors.onSurface),
              title: Text('Take photo', style: AppTextStyles.bodyLarge),
              onTap: () => Navigator.pop(context, 'camera'),
            ),
            ListTile(
              leading: const Icon(AppIcons.photo_library_outlined,
                  color: AppColors.onSurface),
              title:
                  Text('Choose from gallery', style: AppTextStyles.bodyLarge),
              onTap: () => Navigator.pop(context, 'gallery'),
            ),
            ListTile(
              leading:
                  const Icon(AppIcons.delete_outline, color: AppColors.error),
              title: Text('Remove photo',
                  style:
                      AppTextStyles.bodyLarge.copyWith(color: AppColors.error)),
              onTap: () => Navigator.pop(context, 'remove'),
            ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
    if (source == null) return;
    if (source == 'remove') {
      setState(() {
        _newAvatar = null;
        _removeAvatar = true;
      });
      return;
    }
    try {
      final picked = await _picker.pickImage(
        source: source == 'camera' ? ImageSource.camera : ImageSource.gallery,
        imageQuality: 90,
        maxWidth: 1024,
      );
      if (picked == null) return;
      setState(() {
        _newAvatar = picked;
        _removeAvatar = false;
      });
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (mounted) Helpers.snack(context, e.toString(), isError: true);
    }
  }

  Future<void> _save() async {
    if (!_canSave) return;
    setState(() => _saving = true);
    final repo = ref.read(profileRepositoryProvider);
    try {
      if (_removeAvatar) {
        await repo.removeAvatar();
      }
      await repo.updateProfile(
        displayName: _displayNameController.text,
        username: _usernameController.text,
        bio: _bioController.text,
        websiteUrl: _websiteController.text,
        avatarFile: _newAvatar,
        isPrivate: _isPrivate,
      );
      ref.invalidate(myProfileProvider);
      if (!mounted) return;
      Helpers.snack(context, 'Profile updated!');
      context.pop();
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (mounted) {
        Helpers.snack(context, e.toString(), isError: true);
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(myProfileProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        title: Text('Edit Profile', style: AppTextStyles.headingSmall),
        leading: TextButton(
          onPressed: () => context.pop(),
          child: Text('Cancel',
              style: AppTextStyles.bodyMedium.copyWith(color: AppColors.muted)),
        ),
        leadingWidth: 80,
        actions: [
          _SaveAction(enabled: _canSave, busy: _saving, onTap: _save),
          const SizedBox(width: 8),
        ],
      ),
      body: async.when(
        loading: () => const Center(
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
          ),
        ),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(e.toString(), style: AppTextStyles.bodyMedium),
          ),
        ),
        data: (user) {
          if (!_initialized) _hydrate(user);
          return _Form(
            user: user,
            newAvatar: _newAvatar,
            avatarRemoved: _removeAvatar,
            onPickAvatar: _pickAvatar,
            displayNameController: _displayNameController,
            usernameController: _usernameController,
            bioController: _bioController,
            websiteController: _websiteController,
            onUsernameChanged: _onUsernameChanged,
            usernameStatus: _usernameStatus,
            isPrivate: _isPrivate,
            onPrivateChanged: (v) => setState(() => _isPrivate = v),
            onAnyChange: () => setState(() {}),
          );
        },
      ),
    );
  }
}

class _SaveAction extends StatelessWidget {
  final bool enabled;
  final bool busy;
  final VoidCallback onTap;
  const _SaveAction({
    required this.enabled,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: enabled && !busy ? onTap : null,
      child: busy
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
              ),
            )
          : (enabled
              ? ShaderMask(
                  blendMode: BlendMode.srcIn,
                  shaderCallback: (r) =>
                      AppColors.primaryGradient.createShader(r),
                  child: Text(
                    'Save',
                    style: AppTextStyles.button.copyWith(
                      color: AppColors.white,
                    ),
                  ),
                )
              : Text('Save',
                  style:
                      AppTextStyles.button.copyWith(color: AppColors.muted))),
    );
  }
}

class _Form extends StatelessWidget {
  final UserModel user;
  final XFile? newAvatar;
  final bool avatarRemoved;
  final VoidCallback onPickAvatar;
  final TextEditingController displayNameController;
  final TextEditingController usernameController;
  final TextEditingController bioController;
  final TextEditingController websiteController;
  final ValueChanged<String> onUsernameChanged;
  final _UsernameCheck usernameStatus;
  final bool isPrivate;
  final ValueChanged<bool> onPrivateChanged;
  final VoidCallback onAnyChange;

  const _Form({
    required this.user,
    required this.newAvatar,
    required this.avatarRemoved,
    required this.onPickAvatar,
    required this.displayNameController,
    required this.usernameController,
    required this.bioController,
    required this.websiteController,
    required this.onUsernameChanged,
    required this.usernameStatus,
    required this.isPrivate,
    required this.onPrivateChanged,
    required this.onAnyChange,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      children: [
        Center(
          child: GestureDetector(
            onTap: onPickAvatar,
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    gradient: AppColors.primaryGradient,
                    shape: BoxShape.circle,
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: const BoxDecoration(
                      color: AppColors.background,
                      shape: BoxShape.circle,
                    ),
                    child: ClipOval(
                      child: SizedBox(
                        width: 86,
                        height: 86,
                        child: newAvatar != null
                            ? XFileImagePreview(
                                file: newAvatar!,
                                fit: BoxFit.cover,
                                placeholderBuilder: (_) =>
                                    Container(color: AppColors.surfaceVariant),
                                errorBuilder: (_) =>
                                    Container(color: AppColors.surfaceVariant),
                              )
                            : (avatarRemoved
                                ? AvatarWidget(
                                    fallbackText: user.username, size: 86)
                                : AvatarWidget(
                                    avatarUrl: user.avatarUrl,
                                    fallbackText: user.username,
                                    size: 86,
                                  )),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Change photo',
                  style: AppTextStyles.titleMedium
                      .copyWith(color: AppColors.primary),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        const _FieldLabel('Name'),
        TextField(
          controller: displayNameController,
          onChanged: (_) => onAnyChange(),
          cursorColor: AppColors.primary,
          style: AppTextStyles.bodyLarge,
          decoration: _decoration(hint: 'Display name'),
        ),
        const SizedBox(height: 20),
        const _FieldLabel('Username'),
        TextField(
          controller: usernameController,
          onChanged: (v) {
            onUsernameChanged(v);
            onAnyChange();
          },
          cursorColor: AppColors.primary,
          style: AppTextStyles.bodyLarge,
          decoration: _decoration(
            hint: 'unique_handle',
            suffix: _usernameSuffix(),
          ),
        ),
        const SizedBox(height: 20),
        const _FieldLabel('Bio'),
        TextField(
          controller: bioController,
          onChanged: (_) => onAnyChange(),
          cursorColor: AppColors.primary,
          minLines: 2,
          maxLines: 4,
          maxLength: 150,
          style: AppTextStyles.bodyLarge,
          decoration: _decoration(hint: 'Tell people about you...'),
        ),
        const SizedBox(height: 20),
        const _FieldLabel('Website'),
        TextField(
          controller: websiteController,
          onChanged: (_) => onAnyChange(),
          cursorColor: AppColors.primary,
          keyboardType: TextInputType.url,
          style: AppTextStyles.bodyLarge,
          decoration: _decoration(hint: 'https://example.com'),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Private Account', style: AppTextStyles.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      'Only approved followers can see your posts.',
                      style: AppTextStyles.bodySmall,
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: isPrivate,
                onChanged: (v) {
                  onPrivateChanged(v);
                  onAnyChange();
                },
                activeThumbColor: AppColors.primary,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget? _usernameSuffix() {
    switch (usernameStatus) {
      case _UsernameCheck.idle:
        return null;
      case _UsernameCheck.loading:
        return const Padding(
          padding: EdgeInsets.all(12),
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
            ),
          ),
        );
      case _UsernameCheck.available:
        return const Padding(
          padding: EdgeInsets.only(right: 12),
          child: Icon(AppIcons.check_circle_rounded,
              color: AppColors.success, size: 20),
        );
      case _UsernameCheck.taken:
      case _UsernameCheck.invalid:
        return const Padding(
          padding: EdgeInsets.only(right: 12),
          child:
              Icon(AppIcons.cancel_rounded, color: AppColors.error, size: 20),
        );
    }
  }

  InputDecoration _decoration({String? hint, Widget? suffix}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: AppTextStyles.bodyMedium.copyWith(color: AppColors.muted),
      filled: true,
      fillColor: AppColors.surfaceVariant,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      suffixIcon: suffix,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(text, style: AppTextStyles.titleMedium),
    );
  }
}
