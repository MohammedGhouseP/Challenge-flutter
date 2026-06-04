import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_client.dart';
import '../../../core/utils/input_sanitizer.dart';
import 'admin_report_model.dart';
import 'admin_repository.dart';

class AdminReportDetail {
  final AdminReportModel report;
  final Map<String, dynamic>? reportedContent;
  final String? targetUserId;
  final List<AdminLog> adminActions;

  const AdminReportDetail({
    required this.report,
    required this.reportedContent,
    required this.targetUserId,
    required this.adminActions,
  });
}

class ReportsRepository {
  ReportsRepository();

  SupabaseClient get _db => SupabaseService.client;

  Future<List<AdminReportModel>> fetchReports({
    AdminReportStatus? status,
    int page = 0,
    int limit = 25,
  }) async {
    var query = _db
        .from('reports')
        .select('*, reporter:profiles!reports_reporter_id_fkey(username)');

    if (status != null) {
      query = query.eq('status', status.name);
    }

    try {
      final rows = await query
          .order('created_at', ascending: false)
          .range(page * limit, (page + 1) * limit - 1);
      return rows.map(AdminReportModel.fromJson).toList();
    } on PostgrestException catch (e) {
      throw AdminException(e.message);
    }
  }

  Future<int> fetchPendingCount() async {
    try {
      final stats = await _db.rpc('fn_dashboard_stats');
      if (stats is Map<String, dynamic>) {
        return (stats['reports_pending'] as num?)?.toInt() ?? 0;
      }
      return 0;
    } on PostgrestException catch (e) {
      throw AdminException(e.message);
    }
  }

  Future<AdminReportDetail> getReportDetail(String id) async {
    try {
      final raw = await _db.rpc(
        'fn_admin_report_detail',
        params: {'p_report_id': id},
      );
      final json = Map<String, dynamic>.from(raw as Map);
      final report = Map<String, dynamic>.from(json['report'] as Map);
      final content = json['reported_content'];
      final actionRows = (json['admin_actions'] as List<dynamic>? ?? const []);

      return AdminReportDetail(
        report: AdminReportModel.fromJson(report),
        reportedContent:
            content is Map ? Map<String, dynamic>.from(content) : null,
        targetUserId: json['target_user_id'] as String?,
        adminActions: actionRows
            .map((row) => AdminLog.fromJson(
                  Map<String, dynamic>.from(row as Map),
                ))
            .toList(),
      );
    } on PostgrestException catch (e) {
      throw AdminException(e.message);
    } catch (e) {
      throw AdminException('Could not load report detail: $e');
    }
  }

  Future<void> resolveReport(
    String id, {
    required String action,
    String? adminNote,
  }) async {
    const actions = {'warn', 'ban', 'delete', 'dismiss'};
    if (!actions.contains(action)) {
      throw AdminException('Unsupported report action');
    }

    final note = adminNote == null
        ? null
        : InputSanitizer.sanitizeText(adminNote, maxLength: 500);

    try {
      await _db.rpc(
        'fn_resolve_report',
        params: {
          'p_report_id': id,
          'p_action': action,
          'p_admin_note': note,
        },
      );
    } on PostgrestException catch (e) {
      throw AdminException(e.message);
    } catch (e) {
      throw AdminException('Report action failed: $e');
    }
  }
}
