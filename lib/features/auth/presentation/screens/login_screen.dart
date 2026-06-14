import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../core/utils/validators.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../../shared/widgets/gradient_text.dart';
import '../providers/auth_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _onSubmit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    final ok = await ref.read(authControllerProvider.notifier).signIn(
          email: _email.text,
          password: _password.text,
        );
    if (!mounted) return;
    if (ok) {
      final landing =
          await resolveAuthedLanding(ref.read(authRepositoryProvider));
      if (!mounted) return;
      context.go(landing);
    } else {
      final err = ref.read(authControllerProvider).error;
      if (err != null) Helpers.snack(context, err, isError: true);
    }
  }

  Future<void> _forgotPassword() async {
    final email = _email.text.trim();
    if (Validators.email(email) != null) {
      Helpers.snack(context, 'Enter your email above first.', isError: true);
      return;
    }
    final ok = await ref
        .read(authControllerProvider.notifier)
        .sendPasswordReset(email);
    if (!mounted) return;
    if (ok) {
      Helpers.snack(context, 'Reset link sent to $email');
    } else {
      final err = ref.read(authControllerProvider).error;
      if (err != null) Helpers.snack(context, err, isError: true);
    }
  }

  Future<void> _socialSignIn({required bool apple}) async {
    final controller = ref.read(authControllerProvider.notifier);
    final started = apple
        ? await controller.signInWithApple()
        : await controller.signInWithGoogle();
    if (!mounted) return;
    final err = ref.read(authControllerProvider).error;
    if (err != null) {
      Helpers.snack(context, err, isError: true);
      return;
    }
    if (!started) {
      Helpers.snack(context, 'Sign-in canceled.');
      return;
    }
    final landing =
        await resolveAuthedLanding(ref.read(authRepositoryProvider));
    if (!mounted) return;
    if (ref.read(authRepositoryProvider).currentUser != null) {
      context.go(landing);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final showAppleSignIn =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 32),
                GradientText(
                  AppConstants.appName,
                  style: AppTextStyles.displayMedium,
                ),
                const SizedBox(height: 8),
                Text('Welcome back. Log in to continue.',
                    style: AppTextStyles.bodyMedium),
                const SizedBox(height: 40),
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
                  hint: 'Your password',
                  prefixIcon: AppIcons.lock_outline,
                  obscureText: true,
                  textInputAction: TextInputAction.done,
                  validator: Validators.password,
                  onSubmitted: (_) => _onSubmit(),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: auth.loading ? null : _forgotPassword,
                    child: Text('Forgot password?', style: AppTextStyles.link),
                  ),
                ),
                const SizedBox(height: 16),
                AppButton(
                  label: 'Log in',
                  loading: auth.loading,
                  onPressed: auth.loading ? null : _onSubmit,
                ),
                const SizedBox(height: 24),
                _Divider(),
                const SizedBox(height: 16),
                AppButton(
                  label: 'Continue with Google',
                  variant: AppButtonVariant.outline,
                  icon: AppIcons.g_mobiledata_rounded,
                  onPressed:
                      auth.loading ? null : () => _socialSignIn(apple: false),
                ),
                if (showAppleSignIn) ...[
                  const SizedBox(height: 12),
                  AppButton(
                    label: 'Continue with Apple',
                    variant: AppButtonVariant.outline,
                    icon: AppIcons.apple_rounded,
                    onPressed:
                        auth.loading ? null : () => _socialSignIn(apple: true),
                  ),
                ],
                const SizedBox(height: 32),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text("Don't have an account? ",
                        style: AppTextStyles.bodyMedium),
                    GestureDetector(
                      onTap: auth.loading ? null : () => context.go('/signup'),
                      child: Text('Sign up', style: AppTextStyles.link),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(child: Divider(color: AppColors.border)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text('or', style: AppTextStyles.bodySmall),
        ),
        const Expanded(child: Divider(color: AppColors.border)),
      ],
    );
  }
}
