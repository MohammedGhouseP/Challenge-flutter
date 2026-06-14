import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../shared/models/post_model.dart';
import '../providers/create_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class UploadProgressOverlay extends ConsumerWidget {
  final VoidCallback onRetry;
  final VoidCallback onCancel;
  const UploadProgressOverlay({
    super.key,
    required this.onRetry,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(createControllerProvider);
    if (state.status == UploadStatus.idle) {
      return const SizedBox.shrink();
    }
    final isChallenge = state.type == PostType.challenge;

    return Positioned.fill(
      child: ColoredBox(
        color: AppColors.black.withValues(alpha: 0.65),
        child: Center(
          child: Container(
            width: 300,
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: AppColors.black.withValues(alpha: 0.4),
                  blurRadius: 24,
                ),
              ],
            ),
            child: _Body(
              state: state,
              isChallenge: isChallenge,
              onRetry: onRetry,
              onCancel: onCancel,
            ),
          ),
        ),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  final CreateState state;
  final bool isChallenge;
  final VoidCallback onRetry;
  final VoidCallback onCancel;
  const _Body({
    required this.state,
    required this.isChallenge,
    required this.onRetry,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    switch (state.status) {
      case UploadStatus.idle:
        return const SizedBox.shrink();
      case UploadStatus.uploading:
        return _Uploading(
          isChallenge: isChallenge,
          progress: state.uploadProgress,
          uploadingIndex: state.uploadingIndex,
          total: state.mediaList.length,
          onCancel: () =>
              ref.read(createControllerProvider.notifier).cancelUpload(),
        );
      case UploadStatus.success:
        return _Success(isChallenge: isChallenge);
      case UploadStatus.error:
        return _ErrorState(
          message: state.errorMessage ?? 'Something went wrong.',
          onRetry: onRetry,
          onCancel: onCancel,
        );
    }
  }
}

class _Uploading extends StatelessWidget {
  final bool isChallenge;
  final double progress;
  final int uploadingIndex;
  final int total;
  final VoidCallback onCancel;

  const _Uploading({
    required this.isChallenge,
    required this.progress,
    required this.uploadingIndex,
    required this.total,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final pct = (progress * 100).clamp(0, 100).toStringAsFixed(0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const _PulsingUpload(),
        const SizedBox(height: 16),
        Text(
          isChallenge ? 'Launching Challenge...' : 'Uploading...',
          style: AppTextStyles.titleLarge,
        ),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            height: 8,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Container(color: AppColors.surfaceVariant),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: progress.clamp(0.0, 1.0),
                  child: Container(
                    decoration: const BoxDecoration(
                      gradient: AppColors.primaryGradient,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text('$pct%', style: AppTextStyles.headingSmall),
        const SizedBox(height: 4),
        Text(
          total > 1
              ? 'Uploading media $uploadingIndex of $total...'
              : 'Uploading media...',
          style: AppTextStyles.bodySmall,
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: onCancel,
          child: Text('Cancel', style: AppTextStyles.bodyMedium),
        ),
      ],
    );
  }
}

class _PulsingUpload extends StatefulWidget {
  const _PulsingUpload();
  @override
  State<_PulsingUpload> createState() => _PulsingUploadState();
}

class _PulsingUploadState extends State<_PulsingUpload>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) {
        final scale = 0.92 + (_ctrl.value * 0.18);
        return Transform.scale(
          scale: scale,
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              gradient: AppColors.primaryGradient,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary
                      .withValues(alpha: 0.4 * (1 - _ctrl.value)),
                  blurRadius: 22,
                  spreadRadius: 4,
                ),
              ],
            ),
            child: const Icon(AppIcons.cloud_upload_rounded,
                color: AppColors.white, size: 30),
          ),
        );
      },
    );
  }
}

class _Success extends StatelessWidget {
  final bool isChallenge;
  const _Success({required this.isChallenge});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _SuccessCheck(),
        const SizedBox(height: 16),
        Text(
          isChallenge ? 'Challenge Launched! 🔥' : 'Posted! 🎉',
          style: AppTextStyles.titleLarge,
        ),
        const SizedBox(height: 6),
        Text('Heading back to your feed...', style: AppTextStyles.bodySmall),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _SuccessCheck extends StatefulWidget {
  @override
  State<_SuccessCheck> createState() => _SuccessCheckState();
}

class _SuccessCheckState extends State<_SuccessCheck>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..forward();
    _scale = CurvedAnimation(parent: _ctrl, curve: Curves.elasticOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _scale,
      child: Container(
        width: 64,
        height: 64,
        decoration: const BoxDecoration(
          color: AppColors.success,
          shape: BoxShape.circle,
        ),
        child: const Icon(AppIcons.check_rounded,
            color: AppColors.white, size: 36),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  final VoidCallback onCancel;

  const _ErrorState({
    required this.message,
    required this.onRetry,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: AppColors.error.withValues(alpha: 0.15),
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.error, width: 1.5),
          ),
          child: const Icon(AppIcons.error_outline_rounded,
              color: AppColors.error, size: 32),
        ),
        const SizedBox(height: 16),
        Text('Upload failed', style: AppTextStyles.titleLarge),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: AppTextStyles.bodySmall,
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: TextButton(
                onPressed: onCancel,
                child: Text('Cancel', style: AppTextStyles.bodyMedium),
              ),
            ),
            Expanded(
              child: ElevatedButton(
                onPressed: onRetry,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text('Retry'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
