import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/models/message_model.dart';
import '../providers/chat_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class MessageInputBar extends ConsumerStatefulWidget {
  final String chatId;
  const MessageInputBar({super.key, required this.chatId});

  @override
  ConsumerState<MessageInputBar> createState() => _MessageInputBarState();
}

class _MessageInputBarState extends ConsumerState<MessageInputBar> {
  final _controller = TextEditingController();
  final _picker = ImagePicker();
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    final hasText = _controller.text.trim().isNotEmpty;
    if (hasText != _hasText) setState(() => _hasText = hasText);
  }

  Future<void> _send() async {
    final text = _controller.text;
    if (text.trim().isEmpty) return;
    final sent =
        await ref.read(messagesProvider(widget.chatId).notifier).sendText(text);
    if (!mounted) return;
    // Clear only after a confirmed send; on failure the draft stays put so
    // the user can retry without retyping.
    if (sent) {
      _controller.clear();
      setState(() => _hasText = false);
    }
  }

  Future<void> _showAttachmentSheet() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      ),
      builder: (_) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            ListTile(
              leading: const Icon(AppIcons.photo_camera_outlined,
                  color: AppColors.onSurface),
              title: Text('Camera', style: AppTextStyles.bodyLarge),
              onTap: () => Navigator.pop(context, 'camera'),
            ),
            ListTile(
              leading: const Icon(AppIcons.photo_library_outlined,
                  color: AppColors.onSurface),
              title: Text('Gallery', style: AppTextStyles.bodyLarge),
              onTap: () => Navigator.pop(context, 'gallery'),
            ),
            ListTile(
              leading: const Icon(AppIcons.videocam_outlined,
                  color: AppColors.onSurface),
              title: Text('Video', style: AppTextStyles.bodyLarge),
              onTap: () => Navigator.pop(context, 'video'),
            ),
          ],
        ),
      ),
    );
    if (action == null) return;
    try {
      switch (action) {
        case 'camera':
          final f = await _picker.pickImage(source: ImageSource.camera);
          if (f != null) await _sendMedia(f, MessageType.image);
          break;
        case 'gallery':
          final f = await _picker.pickImage(source: ImageSource.gallery);
          if (f != null) await _sendMedia(f, MessageType.image);
          break;
        case 'video':
          final f = await _picker.pickVideo(source: ImageSource.gallery);
          if (f != null) await _sendMedia(f, MessageType.video);
          break;
      }
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (mounted) Helpers.snack(context, e.toString(), isError: true);
    }
  }

  Future<void> _sendMedia(XFile file, MessageType type) async {
    await ref
        .read(messagesProvider(widget.chatId).notifier)
        .sendMedia(file, type);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(messagesProvider(widget.chatId));
    final uploading = state.uploadProgress != null;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border, width: 0.5)),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (uploading)
              LinearProgressIndicator(
                value: state.uploadProgress,
                minHeight: 2,
                backgroundColor: AppColors.surfaceVariant,
                valueColor:
                    const AlwaysStoppedAnimation<Color>(AppColors.primary),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    onPressed: uploading ? null : _showAttachmentSheet,
                    icon: const Icon(AppIcons.attach_file_rounded,
                        color: AppColors.muted),
                  ),
                  Expanded(
                    child: Container(
                      constraints: const BoxConstraints(
                        minHeight: 40,
                        maxHeight: 140,
                      ),
                      decoration: const BoxDecoration(
                        color: AppColors.surfaceVariant,
                        borderRadius: AppRadii.extraLarge,
                      ),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 2),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _controller,
                              minLines: 1,
                              maxLines: 5,
                              cursorColor: AppColors.primary,
                              style: AppTextStyles.bodyMedium,
                              decoration: InputDecoration(
                                hintText: 'Message...',
                                hintStyle: AppTextStyles.bodyMedium
                                    .copyWith(color: AppColors.muted),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding:
                                    const EdgeInsets.symmetric(vertical: 10),
                              ),
                              onSubmitted: (_) => _send(),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Helpers.snack(
                                context, 'Open keyboard emojis 🙂'),
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                                minWidth: 32, minHeight: 32),
                            icon: const Icon(AppIcons.emoji_emotions_outlined,
                                color: AppColors.muted, size: 20),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    transitionBuilder: (child, anim) => ScaleTransition(
                      scale: anim,
                      child: child,
                    ),
                    child: _hasText
                        ? _SendButton(
                            key: const ValueKey('send'),
                            enabled: !state.isSending,
                            onPressed: _send,
                          )
                        : const _MicButton(key: ValueKey('mic')),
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

class _SendButton extends StatelessWidget {
  final bool enabled;
  final VoidCallback onPressed;
  const _SendButton(
      {super.key, required this.enabled, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.6,
      child: Material(
        color: AppColors.transparent,
        child: InkWell(
          onTap: enabled ? onPressed : null,
          customBorder: const CircleBorder(),
          child: Ink(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              gradient: AppColors.primaryGradient,
              shape: BoxShape.circle,
            ),
            child: const Icon(AppIcons.send_rounded,
                color: AppColors.white, size: 20),
          ),
        ),
      ),
    );
  }
}

class _MicButton extends StatelessWidget {
  const _MicButton({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: const Icon(AppIcons.mic_none_rounded,
          color: AppColors.muted, size: 22),
    );
  }
}
