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
import '../../../../shared/widgets/password_strength_indicator.dart';
import '../providers/auth_provider.dart';

class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  ConsumerState<ResetPasswordScreen> createState() =>
      _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void initState() {
    super.initState();
    _password.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _onSubmit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    if (_password.text != _confirm.text) {
      Helpers.snack(context, 'Passwords do not match.', isError: true);
      return;
    }

    // Guard: there must be an active session for updateUser to work.
    if (!SupabaseService.isAuthenticated) {
      Helpers.snack(
        context,
        'Reset link expired. Request a new one.',
        isError: true,
      );
      if (mounted) context.go('/login');
      return;
    }

    final ok = await ref
        .read(authControllerProvider.notifier)
        .updatePasswordAfterRecovery(_password.text);
    if (!mounted) return;
    if (ok) {
      Helpers.snack(context, 'Password updated. You are signed in.');
      context.go('/home');
    } else {
      final err = ref.read(authControllerProvider).error;
      if (err != null) Helpers.snack(context, err, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        title: Text('Reset password', style: AppTextStyles.headingSmall),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                Text(
                  'Choose a new password. After saving you will stay signed in on this device.',
                  style: AppTextStyles.bodyMedium,
                ),
                const SizedBox(height: 24),
                AppTextField(
                  controller: _password,
                  label: 'New password',
                  obscureText: true,
                  validator: Validators.password,
                  textInputAction: TextInputAction.next,
                ),
                PasswordStrengthIndicator(password: _password.text),
                const SizedBox(height: 16),
                AppTextField(
                  controller: _confirm,
                  label: 'Confirm new password',
                  obscureText: true,
                  textInputAction: TextInputAction.done,
                  validator: (v) {
                    if (v == null || v.isEmpty) return 'Confirm your password.';
                    if (v != _password.text) return 'Passwords do not match.';
                    return null;
                  },
                  onSubmitted: (_) => _onSubmit(),
                ),
                const SizedBox(height: 24),
                AppButton(
                  label: 'Update password',
                  loading: auth.loading,
                  onPressed: auth.loading ? null : _onSubmit,
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: auth.loading
                      ? null
                      : () => context.go('/login'),
                  child: Text('Back to log in', style: AppTextStyles.link),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
