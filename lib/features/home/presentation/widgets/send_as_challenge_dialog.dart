import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/post_model.dart';
import '../../../../shared/widgets/app_button.dart';
import '../providers/home_provider.dart';

class SendAsChallengeDialog extends ConsumerStatefulWidget {
  final PostModel originalPost;
  const SendAsChallengeDialog({super.key, required this.originalPost});

  @override
  ConsumerState<SendAsChallengeDialog> createState() =>
      _SendAsChallengeDialogState();
}

class _SendAsChallengeDialogState extends ConsumerState<SendAsChallengeDialog> {
  final _controller = TextEditingController(text: '#');
  PostVisibility _visibility = PostVisibility.public;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_ensureHashPrefix);
  }

  void _ensureHashPrefix() {
    final text = _controller.text;
    if (!text.startsWith('#')) {
      _controller.value = TextEditingValue(
        text: '#$text',
        selection: TextSelection.collapsed(offset: text.length + 1),
      );
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_ensureHashPrefix);
    _controller.dispose();
    super.dispose();
  }

  Future<void> _launch() async {
    final raw = _controller.text.replaceFirst('#', '').trim();
    if (raw.isEmpty) {
      setState(() => _error = 'Enter a keyword.');
      return;
    }
    if (raw.length > 30) {
      setState(() => _error = 'Max 30 characters.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await ref.read(homeRepositoryProvider).sendAsChallenge(
            original: widget.originalPost,
            keyword: raw,
            visibility: _visibility,
          );
      if (!mounted) return;
      Navigator.pop(context);
      ref.invalidate(challengesBarProvider);
      ref.read(feedPostsProvider.notifier).refresh();
      Helpers.snack(context, 'Challenge launched! 🔥');
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not launch. ${e.toString()}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Start a Challenge 🏆', style: AppTextStyles.headingSmall),
            const SizedBox(height: 8),
            Text(
              'Pick a keyword. People who post under it grow your challenge.',
              style: AppTextStyles.bodySmall,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              autofocus: true,
              maxLength: 31, // 30 + '#'
              style: AppTextStyles.bodyLarge,
              cursorColor: AppColors.primary,
              inputFormatters: [
                FilteringTextInputFormatter.deny(RegExp(r'\s')),
              ],
              decoration: InputDecoration(
                counterText: '',
                hintText: '#IceBucket',
                filled: true,
                fillColor: AppColors.surfaceVariant,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                errorText: _error,
              ),
            ),
            const SizedBox(height: 16),
            Text('Visibility', style: AppTextStyles.titleMedium),
            const SizedBox(height: 8),
            _VisibilityToggle(
              value: _visibility,
              onChanged: (v) => setState(() => _visibility = v),
            ),
            const SizedBox(height: 20),
            AppButton(
              label: 'Launch Challenge',
              loading: _busy,
              onPressed: _busy ? null : _launch,
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: _busy ? null : () => Navigator.pop(context),
              child: Text('Cancel', style: AppTextStyles.bodyMedium),
            ),
          ],
        ),
      ),
    );
  }
}

class _VisibilityToggle extends StatelessWidget {
  final PostVisibility value;
  final ValueChanged<PostVisibility> onChanged;

  const _VisibilityToggle({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          _seg('Public', PostVisibility.public),
          _seg('Followers only', PostVisibility.private),
        ],
      ),
    );
  }

  Widget _seg(String label, PostVisibility v) {
    final active = value == v;
    return Expanded(
      child: GestureDetector(
        onTap: () => onChanged(v),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            gradient: active ? AppColors.primaryGradient : null,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: AppTextStyles.bodyMedium.copyWith(
              color: active ? AppColors.white : AppColors.muted,
            ),
          ),
        ),
      ),
    );
  }
}
