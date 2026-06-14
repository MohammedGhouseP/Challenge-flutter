import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class PlatformXFileImagePreview extends StatefulWidget {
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
  State<PlatformXFileImagePreview> createState() =>
      _PlatformXFileImagePreviewState();
}

class _PlatformXFileImagePreviewState extends State<PlatformXFileImagePreview> {
  late Future<Uint8List> _bytes;

  @override
  void initState() {
    super.initState();
    _bytes = widget.file.readAsBytes();
  }

  @override
  void didUpdateWidget(PlatformXFileImagePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file.path != widget.file.path ||
        oldWidget.file.name != widget.file.name) {
      _bytes = widget.file.readAsBytes();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List>(
      future: _bytes,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return widget.errorBuilder?.call(context) ?? const SizedBox.shrink();
        }
        final bytes = snapshot.data;
        if (bytes == null) {
          return widget.placeholderBuilder?.call(context) ??
              const Center(child: CircularProgressIndicator());
        }
        return Image.memory(
          bytes,
          fit: widget.fit,
          width: widget.width,
          height: widget.height,
        );
      },
    );
  }
}
