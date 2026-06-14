import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../../../shared/widgets/avatar_widget.dart';
import '../../data/admin_report_model.dart';
import '../../data/admin_repository.dart';
import '../../data/reports_repository.dart';
import '../providers/reports_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class ReportDetailScreen extends ConsumerWidget {
  final String reportId;

  const ReportDetailScreen({super.key, required this.reportId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(reportDetailProvider(reportId));

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Report detail')),
      body: detail.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not load report.\n$e')),
        data: (value) => RefreshIndicator(
          onRefresh: () async => ref.invalidate(reportDetailProvider(reportId)),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _ReporterCard(report: value.report),
              const SizedBox(height: 12),
              _ReasonCard(report: value.report),
              const SizedBox(height: 12),
              _ReportedContentCard(detail: value),
              const SizedBox(height: 12),
              _HistoryCard(actions: value.adminActions),
              if (value.report.status == AdminReportStatus.pending) ...[
                const SizedBox(height: 16),
                _ActionPanel(detail: value),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ReporterCard extends StatelessWidget {
  final AdminReportModel report;

  const _ReporterCard({required this.report});

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: 'Reporter',
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: AvatarWidget(fallbackText: report.reporterUsername),
        title: Text(
          '@${report.reporterUsername}',
          style: AppTextStyles.bodyLarge,
        ),
        subtitle: Text(
          'Submitted ${Helpers.timeAgo(report.createdAt)}',
          style: AppTextStyles.caption,
        ),
      ),
    );
  }
}

class _ReasonCard extends StatelessWidget {
  final AdminReportModel report;

  const _ReasonCard({required this.report});

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: 'Reason',
      trailing: _ReportStatus(status: report.status),
      child: Text(report.reason, style: AppTextStyles.bodyMedium),
    );
  }
}

class _ReportedContentCard extends StatelessWidget {
  final AdminReportDetail detail;

  const _ReportedContentCard({required this.detail});

  @override
  Widget build(BuildContext context) {
    final content = detail.reportedContent;
    if (content == null) {
      return const _Section(
        title: 'Reported content',
        child: Text('This content is no longer available.'),
      );
    }

    switch (detail.report.targetType) {
      case AdminReportTargetType.user:
        return _Section(
          title: 'Reported user',
          child: _UserCard(user: content),
        );
      case AdminReportTargetType.post:
        return _Section(
          title: 'Reported post',
          child: _PostPreview(post: content),
        );
      case AdminReportTargetType.comment:
        return _Section(
          title: 'Reported comment',
          child: _TextPreview(
            content: content,
            text: content['content'] as String? ?? '',
          ),
        );
      case AdminReportTargetType.message:
        return _Section(
          title: 'Reported message',
          child: _TextPreview(
            content: content,
            text: content['content'] as String? ??
                (content['is_deleted'] == true
                    ? 'Message deleted'
                    : 'Media message'),
          ),
        );
    }
  }
}

class _UserCard extends StatelessWidget {
  final Map<String, dynamic> user;

  const _UserCard({required this.user});

  @override
  Widget build(BuildContext context) {
    final username = user['username'] as String? ?? 'unknown';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: AvatarWidget(
        avatarUrl: user['avatar_url'] as String?,
        fallbackText: username,
      ),
      title: Text('@$username', style: AppTextStyles.bodyLarge),
      subtitle: Text(
        user['display_name'] as String? ?? 'No display name',
        style: AppTextStyles.caption,
      ),
    );
  }
}

class _PostPreview extends StatelessWidget {
  final Map<String, dynamic> post;

  const _PostPreview({required this.post});

  @override
  Widget build(BuildContext context) {
    final media = post['media_urls'] as List<dynamic>? ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ContentAuthor(content: post),
        if (post['caption'] != null) ...[
          const SizedBox(height: 10),
          Text(post['caption'] as String, style: AppTextStyles.bodyMedium),
        ],
        if (media.isNotEmpty) ...[
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.network(
              media.first as String,
              height: 180,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox(
                height: 100,
                child: Center(child: Icon(AppIcons.broken_image_outlined)),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _TextPreview extends StatelessWidget {
  final Map<String, dynamic> content;
  final String text;

  const _TextPreview({required this.content, required this.text});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ContentAuthor(content: content),
        const SizedBox(height: 10),
        Text(text, style: AppTextStyles.bodyMedium),
      ],
    );
  }
}

class _ContentAuthor extends StatelessWidget {
  final Map<String, dynamic> content;

  const _ContentAuthor({required this.content});

  @override
  Widget build(BuildContext context) {
    final raw = content['profiles'];
    final user = raw is Map ? Map<String, dynamic>.from(raw) : null;
    final username = user?['username'] as String? ?? 'unknown';
    return Row(
      children: [
        AvatarWidget(
          avatarUrl: user?['avatar_url'] as String?,
          fallbackText: username,
          size: 32,
        ),
        const SizedBox(width: 8),
        Text('@$username', style: AppTextStyles.titleMedium),
      ],
    );
  }
}

class _HistoryCard extends StatelessWidget {
  final List<AdminLog> actions;

  const _HistoryCard({required this.actions});

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: 'User moderation history',
      child: actions.isEmpty
          ? Text('No previous actions.', style: AppTextStyles.bodySmall)
          : Column(
              children: actions
                  .map(
                    (action) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(AppIcons.history_rounded, size: 18),
                      title: Text(
                        action.action,
                        style: AppTextStyles.bodyMedium,
                      ),
                      subtitle: Text(
                        action.reason ?? 'No note',
                        style: AppTextStyles.caption,
                      ),
                      trailing: Text(
                        Helpers.timeAgo(action.createdAt),
                        style: AppTextStyles.caption,
                      ),
                    ),
                  )
                  .toList(),
            ),
    );
  }
}

class _ActionPanel extends ConsumerWidget {
  final AdminReportDetail detail;

  const _ActionPanel({required this.detail});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canDelete = detail.report.targetType != AdminReportTargetType.user;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: () => _run(context, ref, 'warn'),
          icon: const Icon(AppIcons.warning_amber_rounded),
          label: const Text('Warn User'),
        ),
        OutlinedButton.icon(
          onPressed: () => _run(context, ref, 'ban'),
          icon: const Icon(AppIcons.block_rounded),
          label: const Text('Ban User'),
        ),
        if (canDelete)
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => _run(context, ref, 'delete'),
            icon: const Icon(AppIcons.delete_outline_rounded),
            label: const Text('Delete Content'),
          ),
        TextButton.icon(
          onPressed: () => _run(context, ref, 'dismiss'),
          icon: const Icon(AppIcons.close_rounded),
          label: const Text('Dismiss'),
        ),
      ],
    );
  }

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    String action,
  ) async {
    final note = await _actionDialog(context, action);
    if (note == null || !context.mounted) return;
    try {
      await ref.read(reportsProvider.notifier).resolveReport(
            detail.report.id,
            action: action,
            adminNote: note.trim().isEmpty ? null : note.trim(),
          );
      if (context.mounted) Helpers.snack(context, 'Report resolved.');
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (context.mounted) {
        Helpers.snack(context, e.toString(), isError: true);
      }
    }
  }

  Future<String?> _actionDialog(BuildContext context, String action) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          '${_label(action)} this report?',
          style: AppTextStyles.headingSmall,
        ),
        content: TextField(
          controller: controller,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: 'Admin note (optional)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: Text(_label(action)),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  String _label(String action) => switch (action) {
        'warn' => 'Warn user',
        'ban' => 'Ban user',
        'delete' => 'Delete content',
        _ => 'Dismiss',
      };
}

class _Section extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? trailing;

  const _Section({
    required this.title,
    required this.child,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: AppTextStyles.titleMedium)),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _ReportStatus extends StatelessWidget {
  final AdminReportStatus status;

  const _ReportStatus({required this.status});

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      AdminReportStatus.pending => AppColors.secondary,
      AdminReportStatus.resolved => AppColors.success,
      AdminReportStatus.dismissed => AppColors.muted,
    };
    return Text(
      status.name.toUpperCase(),
      style: AppTextStyles.caption.copyWith(color: color),
    );
  }
}
