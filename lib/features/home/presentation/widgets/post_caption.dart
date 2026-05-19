import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';

class PostCaption extends StatefulWidget {
  final String username;
  final String caption;
  final ValueChanged<String>? onHashtagTap;

  const PostCaption({
    super.key,
    required this.username,
    required this.caption,
    this.onHashtagTap,
  });

  @override
  State<PostCaption> createState() => _PostCaptionState();
}

class _PostCaptionState extends State<PostCaption> {
  bool _expanded = false;

  static final _hashtagRegex = RegExp(r'(#\w+)');

  List<TextSpan> _buildSpans() {
    final text = widget.caption;
    final spans = <TextSpan>[];
    int last = 0;
    for (final match in _hashtagRegex.allMatches(text)) {
      if (match.start > last) {
        spans.add(TextSpan(text: text.substring(last, match.start)));
      }
      final tag = match.group(0)!;
      spans.add(
        TextSpan(
          text: tag,
          style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600),
          recognizer: widget.onHashtagTap == null
              ? null
              : (TapGestureRecognizer()
                ..onTap = () => widget.onHashtagTap!(tag.substring(1))),
        ),
      );
      last = match.end;
    }
    if (last < text.length) {
      spans.add(TextSpan(text: text.substring(last)));
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.caption.trim().isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(widget.username, style: AppTextStyles.titleMedium),
      );
    }

    final body = TextSpan(
      style: AppTextStyles.bodyMedium,
      children: [
        TextSpan(
          text: '${widget.username}  ',
          style: AppTextStyles.titleMedium,
        ),
        ..._buildSpans(),
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final tp = TextPainter(
            text: body,
            maxLines: 3,
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: constraints.maxWidth);

          final overflows = tp.didExceedMaxLines;

          if (!overflows || _expanded) {
            return Text.rich(body);
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(body, maxLines: 3, overflow: TextOverflow.ellipsis),
              GestureDetector(
                onTap: () => setState(() => _expanded = true),
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('...more', style: AppTextStyles.bodySmall),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
