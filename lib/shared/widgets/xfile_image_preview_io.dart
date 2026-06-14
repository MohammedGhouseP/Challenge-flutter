import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class PlatformXFileImagePreview extends StatelessWidget {
  final XFile file;
  final BoxFit fit;
  final double? width;
  final double? height;
  final WidgetBuilder? placeholderBuilder;
  final WidgetBuilder? errorBuilder;

  const PlatformXFileImagePreview({
    super.key,
    required this.file,
    required this.fit,
    this.width,
    this.height,
    this.placeholderBuilder,
    this.errorBuilder,
  });

  @override
  Widget build(BuildContext context) {
    return Image.file(
      File(file.path),
      fit: fit,
      width: width,
      height: height,
      errorBuilder: (_, __, ___) =>
          errorBuilder?.call(context) ?? const SizedBox.shrink(),
    );
  }
}
