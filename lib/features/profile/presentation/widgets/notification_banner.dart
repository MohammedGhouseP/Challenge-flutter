import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../shared/models/notification_model.dart';
import '../../../../shared/widgets/avatar_widget.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

/// Pushes a top-of-screen banner using OverlayEntry, slides it in, then
/// auto-dismisses after 3 seconds (or earlier if tapped/closed).
class NotificationBanner {
  NotificationBanner._();

  static void show(
    BuildContext context, {
    required NotificationModel notification,
    required VoidCallback onTap,
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    final controller = _BannerController();
    late final OverlayEntry entry;

    entry = OverlayEntry(
      builder: (_) => _Banner(
        notification: notification,
        controller: controller,
        onTap: () {
          onTap();
          controller.dismiss();
        },
        onDismissed: () {
          if (entry.mounted) entry.remove();
        },
      ),
    );
    overlay.insert(entry);
    Timer(const Duration(seconds: 3), controller.dismiss);
  }
}

class _BannerController extends ChangeNotifier {
  bool _dismissed = false;
  bool get dismissed => _dismissed;

  void dismiss() {
    if (_dismissed) return;
    _dismissed = true;
    notifyListeners();
  }
}

class _Banner extends StatefulWidget {
  final NotificationModel notification;
  final _BannerController controller;
  final VoidCallback onTap;
  final VoidCallback onDismissed;

  const _Banner({
    required this.notification,
    required this.controller,
    required this.onTap,
    required this.onDismissed,
  });

  @override
  State<_Banner> createState() => _BannerState();
}

class _BannerState extends State<_Banner> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _slide = Tween<Offset>(
      begin: const Offset(0, -1.2),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));
    _ctrl.forward();
    widget.controller.addListener(_onControllerChange);
  }

  Future<void> _onControllerChange() async {
    if (widget.controller.dismissed) {
      await _ctrl.reverse();
      widget.onDismissed();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChange);
    _ctrl.dispose();
    super.dispose();
  }

  String _label() {
    final n = widget.notification;
    final user = n.sender?.username ?? 'someone';
    final challengeTitle = n.challengeTitle ?? 'the challenge';
    switch (n.type) {
      case NotificationType.like:
        return '@$user liked your post';
      case NotificationType.comment:
        return '@$user commented on your post';
      case NotificationType.commentReply:
        return '@$user replied to your comment';
      case NotificationType.follow:
        return '@$user started following you';
      case NotificationType.challenge:
        return '@$user joined a challenge';
      case NotificationType.challengeCall:
        return '@$user challenged you to a 1v1';
      case NotificationType.share:
        return '@$user shared your post';
      case NotificationType.postTag:
        return '@$user tagged you in a post';
      case NotificationType.challengeWinner:
        return 'You won $challengeTitle!';
      case NotificationType.challengeVotingStarted:
        return 'Voting started for $challengeTitle';
      case NotificationType.challengeEndingSoon:
        return '24h left in $challengeTitle';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: MediaQuery.of(context).padding.top + 8,
      left: 12,
      right: 12,
      child: SlideTransition(
        position: _slide,
        child: Material(
          color: AppColors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: widget.onTap,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: const Border(
                  left: BorderSide(color: AppColors.primary, width: 3),
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.black.withValues(alpha: 0.4),
                    blurRadius: 16,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text('🔔', style: AppTextStyles.headingSmall),
                  ),
                  AvatarWidget(
                    avatarUrl: widget.notification.sender?.avatarUrl,
                    fallbackText: widget.notification.sender?.username,
                    size: 32,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _label(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text('Just now', style: AppTextStyles.caption),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: widget.controller.dismiss,
                    icon: const Icon(AppIcons.close_rounded,
                        color: AppColors.muted, size: 18),
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    constraints:
                        const BoxConstraints(minWidth: 28, minHeight: 28),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
