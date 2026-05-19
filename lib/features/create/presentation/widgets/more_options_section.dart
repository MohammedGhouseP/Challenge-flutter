import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../providers/create_provider.dart';

class MoreOptionsSection extends ConsumerWidget {
  const MoreOptionsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(createControllerProvider);
    final notifier = ref.read(createControllerProvider.notifier);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () =>
                notifier.setMoreOptionsExpanded(!state.moreOptionsExpanded),
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  const Icon(Icons.tune_rounded, color: AppColors.onSurface),
                  const SizedBox(width: 10),
                  Expanded(
                    child:
                        Text('More options', style: AppTextStyles.titleMedium),
                  ),
                  AnimatedRotation(
                    duration: const Duration(milliseconds: 200),
                    turns: state.moreOptionsExpanded ? 0.5 : 0,
                    child: const Icon(Icons.keyboard_arrow_down_rounded,
                        color: AppColors.muted),
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 200),
            crossFadeState: state.moreOptionsExpanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            firstChild: const SizedBox(width: double.infinity, height: 0),
            secondChild: Column(
              children: [
                const Divider(height: 1, color: AppColors.divider),
                _Row(
                  icon: Icons.speaker_notes_off_outlined,
                  title: 'Turn off comments',
                  trailing: Switch.adaptive(
                    value: state.commentsDisabled,
                    onChanged: (_) => notifier.toggleCommentsDisabled(),
                    activeThumbColor: AppColors.primary,
                  ),
                ),
                _Row(
                  icon: Icons.location_on_outlined,
                  title: 'Add location',
                  trailing: state.location == null
                      ? const Icon(Icons.add_rounded, color: AppColors.muted)
                      : null,
                  subtitle: state.location,
                  onTap: () => _editLocation(context, notifier, state.location),
                ),
                _Row(
                  icon: Icons.person_add_alt_1_outlined,
                  title: 'Tag people',
                  onTap: () => Helpers.snack(context, 'Coming soon.'),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editLocation(
      BuildContext context, CreateController notifier, String? current) async {
    final controller = TextEditingController(text: current ?? '');
    final value = await showDialog<String?>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: Text('Add location', style: AppTextStyles.headingSmall),
        content: TextField(
          controller: controller,
          cursorColor: AppColors.primary,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'e.g. Brooklyn, NY',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, null),
            child: const Text('Cancel'),
          ),
          if (current != null && current.isNotEmpty)
            TextButton(
              onPressed: () => Navigator.pop(context, ''),
              child: const Text('Remove'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (value == null) return;
    if (value.isEmpty) {
      notifier.setLocation(null);
    } else {
      notifier.setLocation(value);
    }
  }
}

class _Row extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _Row({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Icon(icon, color: AppColors.onSurface),
      title: Text(title, style: AppTextStyles.bodyLarge),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!, style: AppTextStyles.bodySmall),
      trailing: trailing,
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
    );
  }
}
