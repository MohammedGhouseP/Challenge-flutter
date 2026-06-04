import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/supabase/supabase_client.dart';
import '../../data/admin_report_model.dart';
import '../../data/reports_repository.dart';
import 'admin_provider.dart';

enum ReportsFilter { pending, resolved, all }

class ReportsState {
  final ReportsFilter filter;
  final List<AdminReportModel> reports;
  final int page;
  final bool hasMore;
  final bool isLoading;
  final String? error;

  const ReportsState({
    this.filter = ReportsFilter.pending,
    this.reports = const [],
    this.page = 0,
    this.hasMore = true,
    this.isLoading = false,
    this.error,
  });

  ReportsState copyWith({
    ReportsFilter? filter,
    List<AdminReportModel>? reports,
    int? page,
    bool? hasMore,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) =>
      ReportsState(
        filter: filter ?? this.filter,
        reports: reports ?? this.reports,
        page: page ?? this.page,
        hasMore: hasMore ?? this.hasMore,
        isLoading: isLoading ?? this.isLoading,
        error: clearError ? null : error ?? this.error,
      );
}

final reportsRepositoryProvider = Provider<ReportsRepository>((ref) {
  return ReportsRepository();
});

final reportsProvider =
    StateNotifierProvider<ReportsNotifier, ReportsState>((ref) {
  return ReportsNotifier(ref, ref.watch(reportsRepositoryProvider));
});

final pendingReportsCountProvider = FutureProvider<int>((ref) {
  return ref.watch(reportsRepositoryProvider).fetchPendingCount();
});

final reportDetailProvider =
    FutureProvider.autoDispose.family<AdminReportDetail, String>((ref, id) {
  return ref.watch(reportsRepositoryProvider).getReportDetail(id);
});

final reportsRealtimeProvider = Provider.autoDispose<void>((ref) {
  final channel =
      SupabaseService.client.channel('admin:reports').onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'reports',
            callback: (_) {
              ref.invalidate(pendingReportsCountProvider);
              ref.read(reportsProvider.notifier).refresh();
            },
          )..subscribe();

  ref.onDispose(() {
    SupabaseService.client.removeChannel(channel);
  });
});

class ReportsNotifier extends StateNotifier<ReportsState> {
  static const pageSize = 25;

  final Ref _ref;
  final ReportsRepository _repository;

  ReportsNotifier(this._ref, this._repository) : super(const ReportsState()) {
    refresh();
  }

  Future<void> setFilter(ReportsFilter filter) async {
    if (filter == state.filter) return;
    state = ReportsState(filter: filter);
    await refresh();
  }

  Future<void> refresh() async {
    if (state.isLoading) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final reports = await _repository.fetchReports(
        status: _statusFor(state.filter),
        limit: pageSize,
      );
      state = state.copyWith(
        reports: reports,
        page: 0,
        hasMore: reports.length == pageSize,
        isLoading: false,
        clearError: true,
      );
      _ref.invalidate(pendingReportsCountProvider);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> loadNextPage() async {
    if (state.isLoading || !state.hasMore) return;
    state = state.copyWith(isLoading: true, clearError: true);
    final nextPage = state.page + 1;
    try {
      final reports = await _repository.fetchReports(
        status: _statusFor(state.filter),
        page: nextPage,
        limit: pageSize,
      );
      state = state.copyWith(
        reports: [...state.reports, ...reports],
        page: nextPage,
        hasMore: reports.length == pageSize,
        isLoading: false,
        clearError: true,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> resolveReport(
    String id, {
    required String action,
    String? adminNote,
  }) async {
    await _repository.resolveReport(
      id,
      action: action,
      adminNote: adminNote,
    );
    _ref.invalidate(reportDetailProvider(id));
    _ref.invalidate(adminLogsProvider);
    _ref.invalidate(adminUsersProvider);
    _ref.invalidate(pendingReportsCountProvider);
    await refresh();
  }

  AdminReportStatus? _statusFor(ReportsFilter filter) {
    switch (filter) {
      case ReportsFilter.pending:
        return AdminReportStatus.pending;
      case ReportsFilter.resolved:
        return AdminReportStatus.resolved;
      case ReportsFilter.all:
        return null;
    }
  }
}
