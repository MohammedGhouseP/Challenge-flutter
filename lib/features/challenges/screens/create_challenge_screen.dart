import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_text_styles.dart';
import '../../../core/utils/helpers.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/xfile_image_preview.dart';
import '../data/challenge_models.dart';
import '../data/challenges_repository.dart';
import '../providers/challenges_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class CreateChallengeScreen extends ConsumerStatefulWidget {
  const CreateChallengeScreen({super.key});

  @override
  ConsumerState<CreateChallengeScreen> createState() =>
      _CreateChallengeScreenState();
}

class _CreateChallengeScreenState extends ConsumerState<CreateChallengeScreen> {
  static const _categories = [
    'Fitness',
    'Creative',
    'Food',
    'Lifestyle',
    'Learning',
    'Other',
  ];

  final _title = TextEditingController();
  final _description = TextEditingController();
  final _rules = TextEditingController();
  final _hashtag = TextEditingController();
  final _prize = TextEditingController();
  final _maxParticipants = TextEditingController();
  final _picker = ImagePicker();

  ChallengeProofType _proofType = ChallengeProofType.any;
  String _category = _categories.first;
  DateTime _startsAt = DateTime.now();
  DateTime _endsAt = DateTime.now().add(const Duration(days: 7));
  XFile? _cover;
  bool _editingHashtag = false;

  @override
  void initState() {
    super.initState();
    _title.addListener(_syncHashtag);
  }

  @override
  void dispose() {
    _title
      ..removeListener(_syncHashtag)
      ..dispose();
    _description.dispose();
    _rules.dispose();
    _hashtag.dispose();
    _prize.dispose();
    _maxParticipants.dispose();
    super.dispose();
  }

  void _syncHashtag() {
    if (_editingHashtag) return;
    _hashtag.text = ChallengesRepository.slugify(_title.text);
  }

  @override
  Widget build(BuildContext context) {
    final action = ref.watch(createChallengeProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Create challenge')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GestureDetector(
            onTap: _pickCover,
            child: Container(
              height: 170,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: AppColors.surfaceVariant,
                borderRadius: BorderRadius.circular(14),
              ),
              child: _cover == null
                  ? const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(AppIcons.add_photo_alternate_outlined, size: 42),
                        SizedBox(height: 8),
                        Text('Add cover image'),
                      ],
                    )
                  : XFileImagePreview(
                      file: _cover!,
                      fit: BoxFit.cover,
                      placeholderBuilder: (_) =>
                          Container(color: AppColors.surfaceVariant),
                      errorBuilder: (_) =>
                          Container(color: AppColors.surfaceVariant),
                    ),
            ),
          ),
          const SizedBox(height: 18),
          AppTextField(
            controller: _title,
            label: 'Title',
            hint: '30-day movement challenge',
            maxLength: 120,
          ),
          const SizedBox(height: 14),
          AppTextField(
            controller: _description,
            label: 'Description',
            hint: 'What is this challenge about?',
            maxLength: 2200,
            maxLines: 4,
          ),
          const SizedBox(height: 14),
          AppTextField(
            controller: _rules,
            label: 'Rules',
            hint: 'Explain what counts as valid proof',
            maxLength: 5000,
            maxLines: 5,
          ),
          const SizedBox(height: 14),
          AppTextField(
            controller: _hashtag,
            label: 'Hashtag',
            hint: 'auto_generated',
            prefixIcon: AppIcons.tag,
            maxLength: 60,
            onChanged: (_) => _editingHashtag = true,
          ),
          const SizedBox(height: 14),
          Text('Proof type', style: AppTextStyles.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: ChallengeProofType.values
                .map(
                  (type) => ChoiceChip(
                    label: Text(type.name),
                    selected: type == _proofType,
                    onSelected: (_) => setState(() => _proofType = type),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: _category,
            decoration: const InputDecoration(labelText: 'Category'),
            items: _categories
                .map((item) => DropdownMenuItem(value: item, child: Text(item)))
                .toList(),
            onChanged: (value) => setState(() => _category = value!),
          ),
          const SizedBox(height: 14),
          _DateTile(label: 'Starts', value: _startsAt, onTap: _pickStart),
          _DateTile(label: 'Ends', value: _endsAt, onTap: _pickEnd),
          const SizedBox(height: 14),
          AppTextField(
            controller: _maxParticipants,
            label: 'Maximum participants (optional)',
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 14),
          AppTextField(
            controller: _prize,
            label: 'Prize description (optional)',
            maxLength: 500,
            maxLines: 3,
          ),
          const SizedBox(height: 22),
          AppButton(
            label: 'Launch challenge',
            loading: action.loading,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }

  Future<void> _pickCover() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    setState(() => _cover = picked);
  }

  Future<void> _pickStart() async {
    final value = await _pickDate(_startsAt);
    if (value != null) setState(() => _startsAt = value);
  }

  Future<void> _pickEnd() async {
    final value = await _pickDate(_endsAt);
    if (value != null) setState(() => _endsAt = value);
  }

  Future<DateTime?> _pickDate(DateTime initial) async {
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  Future<void> _submit() async {
    final hashtag = ChallengesRepository.slugify(_hashtag.text);
    if (hashtag.length < 3) {
      Helpers.snack(context, 'Add a hashtag with at least 3 characters.',
          isError: true);
      return;
    }
    final created = await ref.read(createChallengeProvider.notifier).create(
          title: _title.text,
          description: _description.text,
          rulesText: _rules.text,
          proofType: _proofType,
          category: _category,
          coverFile: _cover,
          startsAt: _startsAt,
          endsAt: _endsAt,
          hashtag: hashtag,
          maxParticipants: int.tryParse(_maxParticipants.text),
          prizeDescription: _prize.text,
        );
    if (!mounted) return;
    if (created == null) {
      Helpers.snack(
        context,
        ref.read(createChallengeProvider).error ??
            'Could not create challenge.',
        isError: true,
      );
      return;
    }
    ref.invalidate(discoverableChallengesProvider);
    ref.invalidate(trendingChallengesProvider);
    ref.invalidate(unifiedChallengesProvider);
    context.go('/challenges/${created.id}');
  }
}

class _DateTile extends StatelessWidget {
  final String label;
  final DateTime value;
  final VoidCallback onTap;

  const _DateTile({
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label, style: AppTextStyles.titleMedium),
      subtitle:
          Text(value.toLocal().toString(), style: AppTextStyles.bodySmall),
      trailing: const Icon(AppIcons.calendar_month_outlined),
      onTap: onTap,
    );
  }
}
