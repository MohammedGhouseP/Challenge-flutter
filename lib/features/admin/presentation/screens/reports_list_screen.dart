import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/helpers.dart';
import '../../data/admin_report_model.dart';
import '../providers/reports_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class ReportsListScreen extends ConsumerStatefulWidget {
  const ReportsListScreen({super.key});

  @override
  ConsumerState<ReportsListScreen> createState() => _ReportsListScreenState();
}

class _ReportsListScreenState extends ConsumerState<ReportsListScreen> {
  late final ScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController()..addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.extentAfter < 240) {
      ref.read(reportsProvider.notifier).loadNextPage();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(reportsProvider);

    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          TabBar(
            onTap: (index) => ref.read(reportsProvider.notifier).setFilter(
                  ReportsFilter.values[index],
                ),
            tabs: const [
              Tab(text: 'Pending'),
              Tab(text: 'Resolved'),
              Tab(text: 'All'),
            ],
          ),
          Expanded(child: _buildBody(state)),
        ],
      ),
    );
  }

  Widget _buildBody(ReportsState state) {
    if (state.isLoading && state.reports.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.error != null && state.reports.isEmpty) {
      return Center(child: Text('Error: ${state.error}'));
    }
    if (state.reports.isEmpty) {
      return const Center(child: Text('No reports in this queue.'));
    }

    return RefreshIndicator(
      onRefresh: ref.read(reportsProvider.notifier).refresh,
      child: ListView.separated(
        controller: _scrollController,
        itemCount: state.reports.length + (state.isLoading ? 1 : 0),
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          if (index == state.reports.length) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          return _ReportTile(report: state.reports[index]);
        },
      ),
    );
  }
}

class _ReportTile extends StatelessWidget {
  final AdminReportModel report;

  const _ReportTile({required this.report});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: () => context.push('/admin/reports/${report.id}'),
      leading: CircleAvatar(
        backgroundColor: AppColors.surfaceVariant,
        child: Icon(_iconFor(report.targetType), color: AppColors.primary),
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              report.targetType.name.toUpperCase(),
              style: AppTextStyles.titleMedium,
            ),
          ),
          _StatusBadge(status: report.status),
        ],
      ),
      subtitle: Text(
        '${report.reason}\n'
        'Reported by @${report.reporterUsername} '
        '${Helpers.timeAgo(report.createdAt)}',
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.caption,
      ),
      trailing: const Icon(AppIcons.chevron_right_rounded),
    );
  }

  IconData _iconFor(AdminReportTargetType type) {
    switch (type) {
      case AdminReportTargetType.post:
        return AppIcons.photo_outlined;
      case AdminReportTargetType.comment:
        return AppIcons.comment_outlined;
      case AdminReportTargetType.user:
        return AppIcons.person_outline_rounded;
      case AdminReportTargetType.message:
        return AppIcons.chat_bubble_outline_rounded;
    }
  }
}

class _StatusBadge extends StatelessWidget {
  final AdminReportStatus status;

  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      AdminReportStatus.pending => AppColors.secondary,
      AdminReportStatus.resolved => AppColors.success,
      AdminReportStatus.dismissed => AppColors.muted,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color, width: 0.5),
      ),
      child: Text(
        status.name,
        style: AppTextStyles.caption.copyWith(color: color),
      ),
    );
  }
}
