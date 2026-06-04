import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../core/utils/validators.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../providers/profile_provider.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _push = true;
  bool _email = false;
  String _version = '';

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() => _version = '${info.version} (${info.buildNumber})');
    } catch (_) {}
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.parse(url);
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      Helpers.snack(context, 'Could not open $url', isError: true);
    }
  }

  Future<void> _changePassword() async {
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? err;

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppColors.surface,
          title:
              Text('Change password', style: AppTextStyles.headingSmall),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: newCtrl,
                obscureText: true,
                decoration: const InputDecoration(hintText: 'New password'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: confirmCtrl,
                obscureText: true,
                decoration:
                    const InputDecoration(hintText: 'Confirm password'),
              ),
              if (err != null) ...[
                const SizedBox(height: 8),
                Text(err!,
                    style: AppTextStyles.caption
                        .copyWith(color: AppColors.error)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                final policy = Validators.password(newCtrl.text);
                if (policy != null) {
                  setLocal(() => err = policy);
                  return;
                }
                if (newCtrl.text != confirmCtrl.text) {
                  setLocal(() => err = 'Passwords don\'t match.');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (ok != true) return;
    try {
      await ref.read(profileRepositoryProvider).updatePassword(newCtrl.text);
      if (mounted) Helpers.snack(context, 'Password updated.');
    } catch (e) {
      if (mounted) Helpers.snack(context, e.toString(), isError: true);
    }
  }

  Future<void> _logOut() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Log out?', style: AppTextStyles.headingSmall),
        content: Text('You\'ll need to sign in again next time.',
            style: AppTextStyles.bodyMedium),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Log out',
                style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    await ref.read(authControllerProvider.notifier).signOut();
    // Drop every user-scoped cache so the next user starts fresh.
    clearUserScopedCaches(ref);
    if (mounted) {
      // `go` replaces the route stack on the active branch so the
      // previous screens can't be popped back to.
      context.go('/login');
    }
  }

  Future<void> _deleteAccount() async {
    final confirmCtrl = TextEditingController();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Delete account?', style: AppTextStyles.headingSmall),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'This permanently removes your profile, posts, challenges, '
              'and chats. This cannot be undone.',
              style: AppTextStyles.bodyMedium,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: confirmCtrl,
              decoration:
                  const InputDecoration(hintText: 'Type DELETE to confirm'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(
              context,
              confirmCtrl.text.trim().toUpperCase() == 'DELETE',
            ),
            child: const Text('Delete forever',
                style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    try {
      await ref.read(profileRepositoryProvider).deleteAccount();
      if (mounted) context.go('/login');
    } catch (e) {
      if (mounted) Helpers.snack(context, e.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(myProfileProvider).valueOrNull;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded,
              color: AppColors.onBackground),
          onPressed: () => context.pop(),
        ),
        title: Text('Settings', style: AppTextStyles.headingSmall),
      ),
      body: ListView(
        children: [
          const _SectionHeader('Account'),
          _NavTile(
            icon: Icons.edit_outlined,
            label: 'Edit Profile',
            onTap: () => context.push('/profile/edit'),
          ),
          _NavTile(
            icon: Icons.lock_outline_rounded,
            label: 'Change Password',
            onTap: _changePassword,
          ),
          _SwitchTile(
            icon: Icons.privacy_tip_outlined,
            label: 'Private Account',
            value: me?.isPrivate ?? false,
            onChanged: (v) async {
              try {
                await ref
                    .read(profileRepositoryProvider)
                    .updateProfile(isPrivate: v);
                ref.invalidate(myProfileProvider);
              } catch (e) {
                if (!context.mounted) return;
                Helpers.snack(context, e.toString(), isError: true);
              }
            },
          ),
          const _SectionHeader('Notifications'),
          _SwitchTile(
            icon: Icons.notifications_outlined,
            label: 'Push Notifications',
            value: _push,
            onChanged: (v) => setState(() => _push = v),
          ),
          _SwitchTile(
            icon: Icons.mail_outline_rounded,
            label: 'Email Notifications',
            value: _email,
            onChanged: (v) => setState(() => _email = v),
          ),
          const _SectionHeader('Content'),
          _NavTile(
            icon: Icons.block_rounded,
            label: 'Blocked Users',
            onTap: () => Helpers.snack(context, 'Coming soon.'),
          ),
          _NavTile(
            icon: Icons.bookmark_outline_rounded,
            label: 'Saved Posts',
            onTap: () => Helpers.snack(context, 'Coming soon.'),
          ),
          const _SectionHeader('About'),
          _NavTile(
            icon: Icons.description_outlined,
            label: 'Terms of Service',
            onTap: () => _openUrl('https://example.com/terms'),
          ),
          _NavTile(
            icon: Icons.shield_outlined,
            label: 'Privacy Policy',
            onTap: () => _openUrl('https://example.com/privacy'),
          ),
          ListTile(
            leading: const Icon(Icons.info_outline,
                color: AppColors.onSurface),
            title:
                Text('App Version', style: AppTextStyles.bodyLarge),
            trailing: Text(
              _version.isEmpty ? '…' : _version,
              style: AppTextStyles.caption,
            ),
          ),
          const SizedBox(height: 16),
          const _SectionHeader('Danger zone'),
          ListTile(
            onTap: _logOut,
            leading: const Icon(Icons.logout_rounded, color: AppColors.error),
            title: Text(
              'Log out',
              style: AppTextStyles.bodyLarge
                  .copyWith(color: AppColors.error),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: AppButton(
              label: 'Delete Account',
              variant: AppButtonVariant.outline,
              onPressed: _deleteAccount,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String text;
  const _SectionHeader(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
      child: Text(text,
          style: AppTextStyles.bodySmall
              .copyWith(fontWeight: FontWeight.w600)),
    );
  }
}

class _NavTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _NavTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Icon(icon, color: AppColors.onSurface),
      title: Text(label, style: AppTextStyles.bodyLarge),
      trailing:
          const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
    );
  }
}

class _SwitchTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SwitchTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: AppColors.onSurface),
      title: Text(label, style: AppTextStyles.bodyLarge),
      trailing: Switch.adaptive(
        value: value,
        onChanged: onChanged,
        activeThumbColor: AppColors.primary,
      ),
    );
  }
}
