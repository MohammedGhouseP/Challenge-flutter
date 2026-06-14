import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/notifications/push_notification_service.dart';
import '../../../../core/utils/helpers.dart';
import '../../data/profile_repository.dart';
import '../providers/profile_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class NotificationSettingsScreen extends ConsumerStatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  ConsumerState<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends ConsumerState<NotificationSettingsScreen> {
  final _busyKeys = <String>{};
  Map<String, bool> _prefs = ProfileRepository.defaultNotificationPreferences;
  bool _hydrated = false;

  void _hydrate(Map<String, bool>? incoming) {
    if (_hydrated || incoming == null) return;
    _prefs = {
      ...ProfileRepository.defaultNotificationPreferences,
      ...incoming,
    };
    _hydrated = true;
  }

  Future<void> _setPreference(String key, bool value) async {
    if (_busyKeys.contains(key)) return;
    final previous = Map<String, bool>.from(_prefs);
    setState(() {
      _prefs = {..._prefs, key: value};
      _busyKeys.add(key);
    });

    try {
      await ref
          .read(profileRepositoryProvider)
          .updateNotificationPreference(key, value);
      if (key == 'push_notifications') {
        if (value) {
          await PushNotificationService.registerForCurrentUser();
        } else {
          await PushNotificationService.unregisterCurrentUser();
        }
      }
      ref.invalidate(notificationPreferencesProvider);
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (mounted) {
        setState(() => _prefs = previous);
        Helpers.snack(context, e.toString(), isError: true);
      }
    } finally {
      if (mounted) setState(() => _busyKeys.remove(key));
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(notificationPreferencesProvider);
    _hydrate(async.valueOrNull);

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
        title: Text('Notification settings', style: AppTextStyles.headingSmall),
      ),
      body: async.when(
        loading: () => _hydrated
            ? _List(
                prefs: _prefs,
                busyKeys: _busyKeys,
                onChanged: _setPreference,
              )
            : const Center(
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
        data: (_) => _List(
          prefs: _prefs,
          busyKeys: _busyKeys,
          onChanged: _setPreference,
        ),
      ),
    );
  }
}

class _List extends StatelessWidget {
  final Map<String, bool> prefs;
  final Set<String> busyKeys;
  final void Function(String key, bool value) onChanged;

  const _List({
    required this.prefs,
    required this.busyKeys,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        _SwitchRow(
          icon: AppIcons.notifications_active_outlined,
          title: 'Push notifications',
          subtitle: 'Register or remove this device from FCM delivery.',
          value: prefs['push_notifications'] ?? true,
          busy: busyKeys.contains('push_notifications'),
          onChanged: (value) => onChanged('push_notifications', value),
        ),
        const Divider(height: 1, color: AppColors.divider),
        const _SectionHeader('Notification types'),
        _SwitchRow(
          icon: AppIcons.favorite_outline_rounded,
          title: 'Likes',
          value: prefs['likes'] ?? true,
          busy: busyKeys.contains('likes'),
          onChanged: (value) => onChanged('likes', value),
        ),
        _SwitchRow(
          icon: AppIcons.chat_bubble_outline_rounded,
          title: 'Comments',
          value: prefs['comments'] ?? true,
          busy: busyKeys.contains('comments'),
          onChanged: (value) => onChanged('comments', value),
        ),
        _SwitchRow(
          icon: AppIcons.person_add_alt_1_outlined,
          title: 'New followers',
          value: prefs['follows'] ?? true,
          busy: busyKeys.contains('follows'),
          onChanged: (value) => onChanged('follows', value),
        ),
        _SwitchRow(
          icon: AppIcons.flag_outlined,
          title: 'Challenge calls',
          value: prefs['challenge_calls'] ?? true,
          busy: busyKeys.contains('challenge_calls'),
          onChanged: (value) => onChanged('challenge_calls', value),
        ),
        _SwitchRow(
          icon: AppIcons.update_rounded,
          title: 'Challenge updates',
          value: prefs['challenge_updates'] ?? true,
          busy: busyKeys.contains('challenge_updates'),
          onChanged: (value) => onChanged('challenge_updates', value),
        ),
        _SwitchRow(
          icon: AppIcons.emoji_events_outlined,
          title: 'Challenge winner',
          value: prefs['challenge_winner'] ?? true,
          busy: busyKeys.contains('challenge_winner'),
          onChanged: (value) => onChanged('challenge_winner', value),
        ),
        _SwitchRow(
          icon: AppIcons.mail_outline_rounded,
          title: 'Messages',
          value: prefs['messages'] ?? true,
          busy: busyKeys.contains('messages'),
          onChanged: (value) => onChanged('messages', value),
        ),
      ],
    );
  }
}

class _SwitchRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final bool busy;
  final ValueChanged<bool> onChanged;

  const _SwitchRow({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    required this.busy,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SwitchListTile.adaptive(
      value: value,
      onChanged: busy ? null : onChanged,
      activeThumbColor: AppColors.primary,
      secondary: Icon(icon, color: AppColors.onSurface),
      title: Text(title, style: AppTextStyles.bodyLarge),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!, style: AppTextStyles.caption),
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
      child: Text(
        text,
        style: AppTextStyles.bodySmall,
      ),
    );
  }
}
