import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'xfile_image_preview_stub.dart'
    if (dart.library.io) 'xfile_image_preview_io.dart'
    if (dart.library.html) 'xfile_image_preview_web.dart';

class XFileImagePreview extends StatelessWidget {
  final XFile file;
  final BoxFit fit;
  final double? width;
  final double? height;
  final WidgetBuilder? placeholderBuilder;
  final WidgetBuilder? errorBuilder;

  const XFileImagePreview({
    super.key,
    required this.file,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.placeholderBuilder,
    this.errorBuilder,
  });

  @override
  Widget build(BuildContext context) {
    return PlatformXFileImagePreview(
      file: file,
      fit: fit,
      width: width,
      height: height,
      placeholderBuilder: placeholderBuilder,
      errorBuilder: errorBuilder,
    );
  }
}
