import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../data/reports_repository.dart';

class ReportBottomSheet extends ConsumerStatefulWidget {
  final ReportTargetType targetType;
  final String targetId;

  const ReportBottomSheet({
    super.key,
    required this.targetType,
    required this.targetId,
  });

  static Future<void> show(
    BuildContext context, {
    required ReportTargetType targetType,
    required String targetId,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      ),
      builder: (_) => ReportBottomSheet(
        targetType: targetType,
        targetId: targetId,
      ),
    );
  }

  @override
  ConsumerState<ReportBottomSheet> createState() => _ReportBottomSheetState();
}

class _ReportBottomSheetState extends ConsumerState<ReportBottomSheet> {
  ReportReason? _reason;
  bool _submitting = false;

  Future<void> _submit() async {
    final reason = _reason;
    if (reason == null || _submitting) return;
    setState(() => _submitting = true);
    try {
      await ref.read(reportsRepositoryProvider).submitReport(
            targetType: widget.targetType,
            targetId: widget.targetId,
            reason: reason,
          );
      if (!mounted) return;
      Navigator.pop(context);
      Helpers.snack(context, 'Report submitted. Thanks for letting us know.');
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (!mounted) return;
      Helpers.snack(
        context,
        e.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
      setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          10,
          20,
          MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Align(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text('Report ${widget.targetType.name}',
                style: AppTextStyles.headingSmall),
            const SizedBox(height: 6),
            Text(
              'Tell us what is wrong. An admin will review your report.',
              style: AppTextStyles.bodyMedium,
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: ReportReason.values.map((reason) {
                return ChoiceChip(
                  label: Text(reason.label),
                  selected: _reason == reason,
                  onSelected: _submitting
                      ? null
                      : (_) => setState(() => _reason = reason),
                  selectedColor: AppColors.primary,
                  backgroundColor: AppColors.surfaceVariant,
                  side: const BorderSide(color: AppColors.border),
                  labelStyle: AppTextStyles.bodyMedium.copyWith(
                    color: _reason == reason
                        ? AppColors.white
                        : AppColors.onSurface,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _reason == null || _submitting ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: _submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor:
                              AlwaysStoppedAnimation<Color>(AppColors.white),
                        ),
                      )
                    : const Text('Submit report'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
