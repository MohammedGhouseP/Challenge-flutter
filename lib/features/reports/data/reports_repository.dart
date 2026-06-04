import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_client.dart';

enum ReportTargetType { post, comment, user, message }

enum ReportReason { spam, harassment, inappropriate, dangerous, fake }

extension ReportReasonLabel on ReportReason {
  String get label {
    switch (this) {
      case ReportReason.spam:
        return 'Spam';
      case ReportReason.harassment:
        return 'Harassment';
      case ReportReason.inappropriate:
        return 'Inappropriate';
      case ReportReason.dangerous:
        return 'Dangerous';
      case ReportReason.fake:
        return 'Fake';
    }
  }
}

class ReportsRepository {
  SupabaseClient get _db => SupabaseService.client;

  Future<void> submitReport({
    required ReportTargetType targetType,
    required String targetId,
    required ReportReason reason,
  }) async {
    try {
      await _db.rpc(
        'fn_submit_report',
        params: {
          'p_target_type': targetType.name,
          'p_target_id': targetId,
          'p_reason': reason.name,
        },
      );
    } on PostgrestException catch (e) {
      throw Exception(e.message);
    }
  }
}

final reportsRepositoryProvider = Provider<ReportsRepository>((ref) {
  return ReportsRepository();
});
