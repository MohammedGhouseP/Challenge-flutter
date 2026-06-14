import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/supabase/supabase_client.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../core/utils/validators.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../providers/profile_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class EmailChangeScreen extends ConsumerStatefulWidget {
  const EmailChangeScreen({super.key});

  @override
  ConsumerState<EmailChangeScreen> createState() => _EmailChangeScreenState();
}

class _EmailChangeScreenState extends ConsumerState<EmailChangeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _newEmail = TextEditingController();
  final _password = TextEditingController();

  bool _saving = false;
  String? _sentTo;

  String get _currentEmail =>
      SupabaseService.auth.currentUser?.email?.trim() ?? '';

  @override
  void dispose() {
    _newEmail.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (_saving || !_formKey.currentState!.validate()) return;
    final next = _newEmail.text.trim().toLowerCase();
    if (next == _currentEmail.toLowerCase()) {
      Helpers.snack(context, 'Enter a different email address.', isError: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(profileRepositoryProvider).changeEmail(
            newEmail: next,
            password: _password.text,
          );
      if (!mounted) return;
      setState(() {
        _sentTo = next;
        _saving = false;
      });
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
    final sentTo = _sentTo;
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
        title: Text('Change email', style: AppTextStyles.headingSmall),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
          children: [
            if (sentTo != null) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  'Verification email sent to $sentTo. Click the link to confirm.',
                  style: AppTextStyles.bodyMedium,
                ),
              ),
              const SizedBox(height: 20),
            ],
            Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Current email', style: AppTextStyles.titleMedium),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 15,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceVariant,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(AppIcons.mail_outline_rounded,
                            color: AppColors.muted, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _currentEmail.isEmpty
                                ? 'Current email unavailable'
                                : _currentEmail,
                            style: AppTextStyles.bodyLarge.copyWith(
                              color: AppColors.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  AppTextField(
                    controller: _newEmail,
                    label: 'New email',
                    hint: 'you@example.com',
                    prefixIcon: AppIcons.alternate_email_rounded,
                    keyboardType: TextInputType.emailAddress,
                    validator: Validators.email,
                  ),
                  const SizedBox(height: 16),
                  AppTextField(
                    controller: _password,
                    label: 'Confirm password',
                    hint: 'Your current password',
                    prefixIcon: AppIcons.lock_outline_rounded,
                    obscureText: true,
                    validator: (value) {
                      if ((value ?? '').isEmpty) {
                        return 'Password is required';
                      }
                      return null;
                    },
                    onSubmitted: (_) => _submit(),
                  ),
                  const SizedBox(height: 24),
                  AppButton(
                    label: 'Send verification email',
                    loading: _saving,
                    onPressed: _saving ? null : _submit,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
