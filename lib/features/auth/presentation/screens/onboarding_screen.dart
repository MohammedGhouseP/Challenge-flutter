import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/supabase/supabase_client.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/user_model.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/avatar_widget.dart';
import '../../../../shared/widgets/xfile_image_preview.dart';
import '../../../challenges/data/challenge_models.dart';
import '../../../challenges/providers/challenges_provider.dart';
import '../../../profile/presentation/providers/profile_provider.dart';
import '../providers/auth_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

final onboardingChallengeSuggestionsProvider = FutureProvider.autoDispose
    .family<List<ChallengeDefinitionModel>, String>((ref, key) {
  final interests = key
      .split('|')
      .map((item) => item.trim())
      .where((item) => item.isNotEmpty)
      .toList();
  return ref
      .watch(profileRepositoryProvider)
      .fetchOnboardingChallenges(interests);
});

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  static const _categories = [
    ('Fitness', '💪'),
    ('Learning', '📚'),
    ('Creative', '🎨'),
    ('Cooking', '🍳'),
    ('Gaming', '🎮'),
    ('Tech', '💻'),
    ('Music', '🎵'),
    ('Travel', '🌍'),
    ('Other', '•'),
  ];

  final _pageController = PageController();
  final _picker = ImagePicker();
  final _displayNameController = TextEditingController();
  final _selectedInterests = <String>{};
  final _joiningChallengeIds = <String>{};

  XFile? _avatarFile;
  int _page = 0;
  bool _hydrated = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _displayNameController.text = _fallbackDisplayName();
  }

  @override
  void dispose() {
    _pageController.dispose();
    _displayNameController.dispose();
    super.dispose();
  }

  void _hydrate(UserModel? profile) {
    if (_hydrated) return;
    _hydrated = true;
    if (profile != null) {
      _displayNameController.text =
          (profile.displayName?.trim().isNotEmpty ?? false)
              ? profile.displayName!.trim()
              : profile.username;
      _selectedInterests
        ..clear()
        ..addAll(profile.interests.take(5));
    }
  }

  String _fallbackDisplayName() {
    final user = SupabaseService.auth.currentUser;
    final metadata = user?.userMetadata ?? const <String, dynamic>{};
    final raw = metadata['display_name'] as String? ??
        metadata['name'] as String? ??
        metadata['username'] as String? ??
        user?.email?.split('@').first ??
        '';
    return raw.trim();
  }

  String _usernameForInvite(UserModel? profile) {
    if (profile != null && profile.username.trim().isNotEmpty) {
      return profile.username.trim();
    }
    final user = SupabaseService.auth.currentUser;
    final metadata = user?.userMetadata ?? const <String, dynamic>{};
    return (metadata['username'] as String? ??
            user?.email?.split('@').first ??
            'friend')
        .trim();
  }

  Future<void> _pickAvatar() async {
    final source = await showModalBottomSheet<ImageSource?>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(AppIcons.photo_camera_outlined),
              title: Text('Take photo', style: AppTextStyles.bodyLarge),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(AppIcons.photo_library_outlined),
              title:
                  Text('Choose from gallery', style: AppTextStyles.bodyLarge),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 90,
        maxWidth: 1024,
      );
      if (picked == null || !mounted) return;
      final cropped = await _circleCropAvatar(picked);
      if (!mounted) return;
      setState(() => _avatarFile = cropped);
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (mounted) Helpers.snack(context, e.toString(), isError: true);
    }
  }

  Future<XFile> _circleCropAvatar(XFile file) async {
    final bytes = await file.readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final side = math.min(image.width, image.height).toDouble();
    final source = Rect.fromLTWH(
      (image.width - side) / 2,
      (image.height - side) / 2,
      side,
      side,
    );
    const outputSize = 512;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final target = Rect.fromLTWH(
      0,
      0,
      outputSize.toDouble(),
      outputSize.toDouble(),
    );
    final path = Path()..addOval(target);
    canvas.clipPath(path);
    canvas.drawImageRect(image, source, target, Paint());
    final picture = recorder.endRecording();
    final outputImage = await picture.toImage(outputSize, outputSize);
    final data = await outputImage.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return file;
    return XFile.fromData(
      Uint8List.view(data.buffer),
      mimeType: 'image/png',
      name: 'avatar.png',
    );
  }

  Future<void> _goToPage(int page) async {
    if (page == 1 && _displayNameController.text.trim().isEmpty) {
      Helpers.snack(context, 'Enter a display name or skip the avatar only.',
          isError: true);
      return;
    }
    if (page == 2 && _selectedInterests.isEmpty) {
      Helpers.snack(context, 'Pick at least one interest.', isError: true);
      return;
    }
    await _pageController.animateToPage(
      page,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _joinChallenge(ChallengeDefinitionModel challenge) async {
    if (_joiningChallengeIds.contains(challenge.id)) return;
    setState(() => _joiningChallengeIds.add(challenge.id));
    try {
      await ref.read(challengesRepositoryProvider).joinChallenge(challenge.id);
      ref.invalidate(onboardingChallengeSuggestionsProvider);
      ref.invalidate(myChallengeParticipantProvider(challenge.id));
      if (mounted) Helpers.snack(context, 'Joined ${challenge.title}.');
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (mounted) Helpers.snack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _joiningChallengeIds.remove(challenge.id));
    }
  }

  Future<void> _inviteFriends(UserModel? profile) async {
    final username = _usernameForInvite(profile);
    await SharePlus.instance.share(
      ShareParams(
        text: 'Join me on DareDrop: daredrop://invite/$username',
        subject: 'Join me on DareDrop',
      ),
    );
  }

  Future<void> _finish() async {
    if (_saving) return;
    if (_selectedInterests.isEmpty) {
      Helpers.snack(context, 'Pick at least one interest.', isError: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(profileRepositoryProvider).completeOnboarding(
            displayName: _displayNameController.text,
            interests: _selectedInterests.toList(),
            avatarFile: _avatarFile,
          );
      ref.invalidate(currentProfileProvider);
      ref.invalidate(myProfileProvider);
      if (!mounted) return;
      context.go('/home');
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
    final profileAsync = ref.watch(currentProfileProvider);
    final profile = profileAsync.valueOrNull;
    if (profile?.onboardingComplete == true && !_saving) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        context.go(profile!.isAdmin ? '/admin' : '/home');
      });
    }
    _hydrate(profile);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            _ProgressHeader(page: _page),
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (page) => setState(() => _page = page),
                children: [
                  _AvatarNameStep(
                    displayNameController: _displayNameController,
                    avatarFile: _avatarFile,
                    existingAvatarUrl: profile?.avatarUrl,
                    fallbackText: profile?.username ?? _fallbackDisplayName(),
                    onPickAvatar: _pickAvatar,
                    onSkipAvatar: () => _goToPage(1),
                    onNext: () => _goToPage(1),
                  ),
                  _InterestsStep(
                    categories: _categories,
                    selected: _selectedInterests,
                    onToggle: (interest) {
                      setState(() {
                        if (_selectedInterests.contains(interest)) {
                          _selectedInterests.remove(interest);
                        } else if (_selectedInterests.length < 5) {
                          _selectedInterests.add(interest);
                        } else {
                          Helpers.snack(
                            context,
                            'Pick up to 5 interests.',
                            isError: true,
                          );
                        }
                      });
                    },
                    onBack: () => _goToPage(0),
                    onNext: () => _goToPage(2),
                  ),
                  _ChallengeSuggestionsStep(
                    interestsKey: _selectedInterests.join('|'),
                    joiningChallengeIds: _joiningChallengeIds,
                    onJoin: _joinChallenge,
                    onInvite: () => _inviteFriends(profile),
                    onBack: () => _goToPage(1),
                    onFinish: _finish,
                    saving: _saving,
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

class _ProgressHeader extends StatelessWidget {
  final int page;
  const _ProgressHeader({required this.page});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Progress ${page + 1}/3', style: AppTextStyles.caption),
          const SizedBox(height: 8),
          Row(
            children: List.generate(3, (index) {
              return Expanded(
                child: Container(
                  height: 4,
                  margin: EdgeInsets.only(right: index == 2 ? 0 : 6),
                  decoration: BoxDecoration(
                    color: index <= page ? AppColors.primary : AppColors.border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

class _AvatarNameStep extends StatelessWidget {
  final TextEditingController displayNameController;
  final XFile? avatarFile;
  final String? existingAvatarUrl;
  final String fallbackText;
  final VoidCallback onPickAvatar;
  final VoidCallback onSkipAvatar;
  final VoidCallback onNext;

  const _AvatarNameStep({
    required this.displayNameController,
    required this.avatarFile,
    required this.existingAvatarUrl,
    required this.fallbackText,
    required this.onPickAvatar,
    required this.onSkipAvatar,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
      children: [
        Text('Set up your profile', style: AppTextStyles.displayMedium),
        const SizedBox(height: 8),
        Text(
          'Choose how people will recognize you in challenges.',
          style: AppTextStyles.bodyMedium,
        ),
        const SizedBox(height: 36),
        Center(
          child: GestureDetector(
            onTap: onPickAvatar,
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: const BoxDecoration(
                    gradient: AppColors.primaryGradient,
                    shape: BoxShape.circle,
                  ),
                  child: ClipOval(
                    child: SizedBox(
                      width: 116,
                      height: 116,
                      child: avatarFile != null
                          ? XFileImagePreview(file: avatarFile!)
                          : AvatarWidget(
                              avatarUrl: existingAvatarUrl,
                              fallbackText: fallbackText,
                              size: 116,
                            ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Camera or gallery',
                  style: AppTextStyles.titleMedium
                      .copyWith(color: AppColors.primary),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 30),
        Text('Display name', style: AppTextStyles.titleMedium),
        const SizedBox(height: 8),
        TextField(
          controller: displayNameController,
          maxLength: 50,
          style: AppTextStyles.bodyLarge,
          cursorColor: AppColors.primary,
          decoration: InputDecoration(
            hintText: 'Your name',
            counterText: '',
            filled: true,
            fillColor: AppColors.surfaceVariant,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 28),
        AppButton(label: 'Next', onPressed: onNext),
        const SizedBox(height: 10),
        TextButton(
          onPressed: onSkipAvatar,
          child: Text('Skip avatar', style: AppTextStyles.link),
        ),
      ],
    );
  }
}

class _InterestsStep extends StatelessWidget {
  final List<(String, String)> categories;
  final Set<String> selected;
  final ValueChanged<String> onToggle;
  final VoidCallback onBack;
  final VoidCallback onNext;

  const _InterestsStep({
    required this.categories,
    required this.selected,
    required this.onToggle,
    required this.onBack,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
      children: [
        Text('Pick interests', style: AppTextStyles.displayMedium),
        const SizedBox(height: 8),
        Text(
          'Choose 1 to 5 categories so your first challenges feel relevant.',
          style: AppTextStyles.bodyMedium,
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: categories.map((item) {
            final isSelected = selected.contains(item.$1);
            return FilterChip(
              selected: isSelected,
              onSelected: (_) => onToggle(item.$1),
              label: Text('${item.$2} ${item.$1}'),
              labelStyle: AppTextStyles.bodyMedium.copyWith(
                color: isSelected ? AppColors.white : AppColors.onSurface,
              ),
              selectedColor: AppColors.primary,
              backgroundColor: AppColors.surfaceVariant,
              checkmarkColor: AppColors.white,
              side: BorderSide(
                color: isSelected ? AppColors.primary : AppColors.border,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 28),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: 'Back',
                variant: AppButtonVariant.outline,
                onPressed: onBack,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: AppButton(label: 'Next', onPressed: onNext)),
          ],
        ),
      ],
    );
  }
}

class _ChallengeSuggestionsStep extends ConsumerWidget {
  final String interestsKey;
  final Set<String> joiningChallengeIds;
  final ValueChanged<ChallengeDefinitionModel> onJoin;
  final VoidCallback onInvite;
  final VoidCallback onBack;
  final VoidCallback onFinish;
  final bool saving;

  const _ChallengeSuggestionsStep({
    required this.interestsKey,
    required this.joiningChallengeIds,
    required this.onJoin,
    required this.onInvite,
    required this.onBack,
    required this.onFinish,
    required this.saving,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(onboardingChallengeSuggestionsProvider(
      interestsKey,
    ));
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
      children: [
        Text('Suggested challenges', style: AppTextStyles.displayMedium),
        const SizedBox(height: 8),
        Text(
          'Join one now or head into the app and explore later.',
          style: AppTextStyles.bodyMedium,
        ),
        const SizedBox(height: 22),
        async.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
              ),
            ),
          ),
          error: (e, _) => _EmptyChallenges(message: e.toString()),
          data: (challenges) {
            if (challenges.isEmpty) {
              return const _EmptyChallenges(
                message:
                    'No matching challenges yet. Explore all categories after setup.',
              );
            }
            return Column(
              children: challenges
                  .map(
                    (challenge) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _ChallengeSuggestionCard(
                        challenge: challenge,
                        joining: joiningChallengeIds.contains(challenge.id),
                        onJoin: () => onJoin(challenge),
                      ),
                    ),
                  )
                  .toList(),
            );
          },
        ),
        const SizedBox(height: 18),
        AppButton(
          label: 'Invite friends',
          variant: AppButtonVariant.outline,
          icon: AppIcons.ios_share_rounded,
          onPressed: onInvite,
        ),
        const SizedBox(height: 12),
        AppButton(
          label: 'Go to app',
          loading: saving,
          onPressed: saving ? null : onFinish,
        ),
        const SizedBox(height: 10),
        TextButton(
          onPressed: saving ? null : onBack,
          child: Text('Back', style: AppTextStyles.link),
        ),
      ],
    );
  }
}

class _ChallengeSuggestionCard extends StatelessWidget {
  final ChallengeDefinitionModel challenge;
  final bool joining;
  final VoidCallback onJoin;

  const _ChallengeSuggestionCard({
    required this.challenge,
    required this.joining,
    required this.onJoin,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.horizontal(
              left: Radius.circular(8),
            ),
            child: SizedBox(
              width: 92,
              height: 92,
              child: challenge.coverUrl == null || challenge.coverUrl!.isEmpty
                  ? Container(
                      color: AppColors.surfaceVariant,
                      alignment: Alignment.center,
                      child: const Icon(AppIcons.flag_outlined,
                          color: AppColors.muted),
                    )
                  : CachedNetworkImage(
                      imageUrl: challenge.coverUrl!,
                      fit: BoxFit.cover,
                      placeholder: (_, __) =>
                          Container(color: AppColors.surfaceVariant),
                      errorWidget: (_, __, ___) =>
                          Container(color: AppColors.surfaceVariant),
                    ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    challenge.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${Helpers.formatCount(challenge.participantCount)} participants',
                    style: AppTextStyles.caption,
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 34,
                    child: FilledButton(
                      onPressed: joining ? null : onJoin,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        disabledBackgroundColor: AppColors.surfaceVariant,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: joining
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                    AppColors.white),
                              ),
                            )
                          : const Text('Join'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyChallenges extends StatelessWidget {
  final String message;
  const _EmptyChallenges({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        message,
        style: AppTextStyles.bodyMedium.copyWith(color: AppColors.muted),
      ),
    );
  }
}
