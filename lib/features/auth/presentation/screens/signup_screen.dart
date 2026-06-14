import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../core/utils/validators.dart';
import '../../../../shared/widgets/password_strength_indicator.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../../shared/widgets/gradient_text.dart';
import '../providers/auth_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class SignupScreen extends ConsumerStatefulWidget {
  const SignupScreen({super.key});

  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends ConsumerState<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Rebuild on each keystroke so the password strength indicator
    // updates in lock-step with what the user typed.
    _password.addListener(_onPasswordChanged);
  }

  void _onPasswordChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _password.removeListener(_onPasswordChanged);
    _username.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _onSubmit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    final ok = await ref.read(authControllerProvider.notifier).signUp(
          username: _username.text,
          email: _email.text,
          password: _password.text,
        );
    if (!mounted) return;
    if (ok) {
      Helpers.snack(context, 'Account created. Welcome!');
      final landing =
          await resolveAuthedLanding(ref.read(authRepositoryProvider));
      if (!mounted) return;
      context.go(landing);
    } else {
      final err = ref.read(authControllerProvider).error;
      if (err != null) Helpers.snack(context, err, isError: true);
    }
  }

  Future<void> _openUrl(String url) async {
    final ok = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) {
      Helpers.snack(context, 'Could not open $url', isError: true);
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
        leading: IconButton(
          icon: const Icon(AppIcons.arrow_back, color: AppColors.onBackground),
          onPressed: () => context.go('/login'),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GradientText(
                  'Create account',
                  style: AppTextStyles.displayMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  'Join the community and start your first challenge.',
                  style: AppTextStyles.bodyMedium,
                ),
                const SizedBox(height: 32),
                AppTextField(
                  controller: _username,
                  label: 'Username',
                  hint: 'unique_handle',
                  prefixIcon: AppIcons.alternate_email,
                  validator: Validators.username,
                ),
                const SizedBox(height: 16),
                AppTextField(
                  controller: _email,
                  label: 'Email',
                  hint: 'you@example.com',
                  prefixIcon: AppIcons.mail_outline,
                  keyboardType: TextInputType.emailAddress,
                  validator: Validators.email,
                ),
                const SizedBox(height: 16),
                AppTextField(
                  controller: _password,
                  label: 'Password',
                  hint: '8+ chars, upper, number, symbol',
                  prefixIcon: AppIcons.lock_outline,
                  obscureText: true,
                  validator: Validators.password,
                ),
                PasswordStrengthIndicator(password: _password.text),
                const SizedBox(height: 16),
                AppTextField(
                  controller: _confirm,
                  label: 'Confirm password',
                  hint: 'Re-enter password',
                  prefixIcon: AppIcons.lock_outline,
                  obscureText: true,
                  textInputAction: TextInputAction.done,
                  validator: (v) =>
                      Validators.confirmPassword(v, _password.text),
                  onSubmitted: (_) => _onSubmit(),
                ),
                const SizedBox(height: 24),
                AppButton(
                  label: 'Sign up',
                  loading: auth.loading,
                  onPressed: auth.loading ? null : _onSubmit,
                ),
                const SizedBox(height: 12),
                Text.rich(
                  TextSpan(
                    style: AppTextStyles.caption,
                    children: [
                      const TextSpan(text: 'By signing up you agree to our '),
                      TextSpan(
                        text: 'Terms of Service',
                        style: AppTextStyles.link,
                        recognizer: TapGestureRecognizer()
                          ..onTap =
                              () => _openUrl(AppConstants.termsOfServiceUrl),
                      ),
                      const TextSpan(text: ' and '),
                      TextSpan(
                        text: 'Privacy Policy',
                        style: AppTextStyles.link,
                        recognizer: TapGestureRecognizer()
                          ..onTap =
                              () => _openUrl(AppConstants.privacyPolicyUrl),
                      ),
                      const TextSpan(text: '.'),
                    ],
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('Already have an account? ',
                        style: AppTextStyles.bodyMedium),
                    GestureDetector(
                      onTap: auth.loading ? null : () => context.go('/login'),
                      child: Text('Log in', style: AppTextStyles.link),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
