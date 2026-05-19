import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';

/// Custom controller that re-spans the editing value so #hashtags render in
/// the primary purple. Built on top of TextEditingController.buildTextSpan.
class HashtagTextEditingController extends TextEditingController {
  HashtagTextEditingController({super.text});

  static final _hashtag = RegExp(r'(#\w+)');

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final base = style ?? AppTextStyles.bodyLarge;
    if (text.isEmpty) return TextSpan(text: text, style: base);

    final spans = <TextSpan>[];
    int last = 0;
    for (final match in _hashtag.allMatches(text)) {
      if (match.start > last) {
        spans.add(TextSpan(text: text.substring(last, match.start)));
      }
      spans.add(TextSpan(
        text: text.substring(match.start, match.end),
        style: const TextStyle(
          color: AppColors.primary,
          fontWeight: FontWeight.w600,
        ),
      ));
      last = match.end;
    }
    if (last < text.length) {
      spans.add(TextSpan(text: text.substring(last)));
    }
    return TextSpan(style: base, children: spans);
  }
}

class CaptionField extends StatefulWidget {
  final HashtagTextEditingController controller;
  final ValueChanged<String> onChanged;
  final String hint;
  final int maxChars;

  const CaptionField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.hint = 'Write a caption...',
    this.maxChars = 2200,
  });

  @override
  State<CaptionField> createState() => _CaptionFieldState();
}

class _CaptionFieldState extends State<CaptionField> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_listener);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_listener);
    super.dispose();
  }

  void _listener() {
    widget.onChanged(widget.controller.text);
    setState(() {}); // refresh char counter
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.controller.text.characters.length;
    final overLimit = count > widget.maxChars;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: widget.controller,
          maxLines: 6,
          minLines: 3,
          maxLength: widget.maxChars,
          maxLengthEnforcement: MaxLengthEnforcement.enforced,
          cursorColor: AppColors.primary,
          style: AppTextStyles.bodyLarge,
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle:
                AppTextStyles.bodyMedium.copyWith(color: AppColors.muted),
            filled: true,
            fillColor: AppColors.surfaceVariant,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
            contentPadding: const EdgeInsets.symmetric(
                horizontal: 14, vertical: 12),
            counterText: '',
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            const Spacer(),
            Text(
              '$count / ${widget.maxChars}',
              style: AppTextStyles.caption.copyWith(
                color: overLimit ? AppColors.error : AppColors.muted,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
