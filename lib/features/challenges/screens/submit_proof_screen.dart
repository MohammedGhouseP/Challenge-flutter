import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_text_styles.dart';
import '../../../core/utils/helpers.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/xfile_image_preview.dart';
import '../data/challenge_models.dart';
import '../providers/challenges_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class SubmitProofScreen extends ConsumerStatefulWidget {
  final String challengeId;

  const SubmitProofScreen({super.key, required this.challengeId});

  @override
  ConsumerState<SubmitProofScreen> createState() => _SubmitProofScreenState();
}

class _SubmitProofScreenState extends ConsumerState<SubmitProofScreen> {
  final _picker = ImagePicker();
  final _caption = TextEditingController();
  XFile? _media;

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final challenge = ref.watch(challengeDetailProvider(widget.challengeId));
    final participant =
        ref.watch(myChallengeParticipantProvider(widget.challengeId));
    final action = ref.watch(submitProofProvider(widget.challengeId));

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Submit proof')),
      body: challenge.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (value) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(value.title, style: AppTextStyles.headingSmall),
            const SizedBox(height: 6),
            Text(
              'Proof type: ${value.proofType.name}',
              style: AppTextStyles.bodySmall,
            ),
            const SizedBox(height: 18),
            if (_media != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: 220,
                  width: double.infinity,
                  child: _isVideoFile(_media!)
                      ? Container(
                          color: AppColors.surfaceVariant,
                          alignment: Alignment.center,
                          child: const Icon(AppIcons.videocam_outlined),
                        )
                      : XFileImagePreview(
                          file: _media!,
                          fit: BoxFit.cover,
                          placeholderBuilder: (_) =>
                              Container(color: AppColors.surfaceVariant),
                          errorBuilder: (_) => Container(
                            color: AppColors.surfaceVariant,
                            child: const Icon(AppIcons.videocam_outlined),
                          ),
                        ),
                ),
              ),
            if (value.proofType != ChallengeProofType.text) ...[
              const SizedBox(height: 12),
              AppButton(
                label: _media == null ? 'Pick photo or video' : 'Change media',
                variant: AppButtonVariant.outline,
                icon: AppIcons.add_photo_alternate_outlined,
                onPressed: () => _pickMedia(value.proofType),
              ),
            ],
            const SizedBox(height: 18),
            AppTextField(
              controller: _caption,
              label: 'Caption',
              hint: value.proofType == ChallengeProofType.text
                  ? 'Describe your proof'
                  : 'Add context (optional)',
              maxLength: 2200,
              maxLines: 5,
              textInputAction: TextInputAction.newline,
            ),
            const SizedBox(height: 22),
            AppButton(
              label: 'Submit proof',
              loading: action.loading,
              onPressed: participant.valueOrNull == null
                  ? null
                  : () => _submit(value.proofType, participant.value!),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickMedia(ChallengeProofType proofType) async {
    final picked = switch (proofType) {
      ChallengeProofType.photo =>
        await _picker.pickImage(source: ImageSource.gallery),
      ChallengeProofType.video =>
        await _picker.pickVideo(source: ImageSource.gallery),
      ChallengeProofType.text ||
      ChallengeProofType.any =>
        await _picker.pickMedia(),
    };
    if (picked == null) return;
    setState(() => _media = picked);
  }

  Future<void> _submit(
    ChallengeProofType proofType,
    ChallengeParticipantModel participant,
  ) async {
    if ((proofType == ChallengeProofType.photo ||
            proofType == ChallengeProofType.video) &&
        _media == null) {
      Helpers.snack(context, 'Choose a photo or video.', isError: true);
      return;
    }
    if (proofType == ChallengeProofType.any &&
        _media == null &&
        _caption.text.trim().isEmpty) {
      Helpers.snack(context, 'Add proof before submitting.', isError: true);
      return;
    }
    final ok =
        await ref.read(submitProofProvider(widget.challengeId).notifier).submit(
              participantId: participant.id,
              mediaFiles: _media == null ? const [] : [_media!],
              caption: _caption.text,
            );
    if (!mounted) return;
    if (ok) {
      Helpers.snack(context, 'Proof submitted for review.');
      context.pop();
    } else {
      final error = ref.read(submitProofProvider(widget.challengeId)).error;
      Helpers.snack(context, error ?? 'Could not submit proof.', isError: true);
    }
  }
}

bool _isVideoFile(XFile file) {
  final mime = file.mimeType;
  if (mime != null) return mime.startsWith('video/');
  final source = file.name.isNotEmpty ? file.name : file.path;
  final ext = p.extension(source).toLowerCase();
  return {'.mp4', '.mov', '.m4v', '.webm', '.3gp', '.avi', '.mkv'}
      .contains(ext);
}
