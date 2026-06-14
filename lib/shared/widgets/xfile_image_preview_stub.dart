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
    return FutureBuilder(
      future: file.readAsBytes(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return errorBuilder?.call(context) ?? const SizedBox.shrink();
        }
        final bytes = snapshot.data;
        if (bytes == null) {
          return placeholderBuilder?.call(context) ??
              const Center(child: CircularProgressIndicator());
        }
        return Image.memory(
          bytes,
          fit: fit,
          width: width,
          height: height,
        );
      },
    );
  }
}
