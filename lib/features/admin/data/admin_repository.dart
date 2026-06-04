import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_client.dart';
import '../../../core/utils/input_sanitizer.dart';
import '../../../shared/models/challenge_model.dart';
import '../../../shared/models/user_model.dart';
import '../../../shared/utils/search_utils.dart';

class AdminException implements Exception {
  final String message;
  AdminException(this.message);
  @override
  String toString() => message;
}

class BlockedKeyword {
  final String id;
  final String keyword;
  final String? reason;
  final String? blockedBy;
  final DateTime createdAt;

  const BlockedKeyword({
    required this.id,
    required this.keyword,
    this.reason,
    this.blockedBy,
    required this.createdAt,
  });

  factory BlockedKeyword.fromJson(Map<String, dynamic> json) => BlockedKeyword(
        id: json['id'] as String,
        keyword: json['keyword'] as String,
        reason: json['reason'] as String?,
        blockedBy: json['blocked_by'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
      );
}

class AdminLog {
  final String id;
  final String? adminId;
  final String action;
  final String? targetType;
  final String? targetId;
  final String? reason;
  final DateTime createdAt;

  const AdminLog({
    required this.id,
    this.adminId,
    required this.action,
    this.targetType,
    this.targetId,
    this.reason,
    required this.createdAt,
  });

  factory AdminLog.fromJson(Map<String, dynamic> json) => AdminLog(
        id: json['id'] as String,
        adminId: json['admin_id'] as String?,
        action: json['action'] as String,
        targetType: json['target_type'] as String?,
        targetId: json['target_id'] as String?,
        reason: json['reason'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
      );
}

/// Thin wrapper around the admin RPCs in migration 0006. Every method
/// here ultimately calls a `SECURITY DEFINER` RPC that re-checks
/// `is_admin` on the server — so a tampered client can't bypass these.
class AdminRepository {
  AdminRepository();

  SupabaseClient get _db => SupabaseService.client;

  // ------------------------------------------------------------------
  // Listings
  // ------------------------------------------------------------------

  Future<List<UserModel>> fetchUsers({
    String? query,
    bool bannedOnly = false,
    String? cursor,
    int limit = 50,
  }) async {
    var filter = _db.from('profiles').select();

    final q =
        query == null ? '' : InputSanitizer.sanitizeText(query, maxLength: 60);
    final safe = sanitizeSearchQuery(q);
    if (bannedOnly) {
      filter = filter.eq('is_banned', true);
    }

    String? createdAt;
    String? id;
    if (cursor != null) {
      final decoded = AdminCursorCodec.decode(cursor);
      createdAt = decoded.createdAt.toUtc().toIso8601String();
      id = decoded.id;
    }

    final searchFilters = safe.isEmpty
        ? const <String>['']
        : <String>[
            'username.ilike.%$safe%',
            'display_name.ilike.%$safe%',
          ];
    final cursorFilters = createdAt == null || id == null
        ? const <String>['']
        : <String>[
            'created_at.lt.$createdAt',
            'and(created_at.eq.$createdAt,id.lt.$id)',
          ];
    final orFilters = <String>[
      for (final search in searchFilters)
        for (final cursor in cursorFilters)
          if (search.isNotEmpty && cursor.isNotEmpty)
            'and($search,$cursor)'
          else if (search.isNotEmpty)
            search
          else if (cursor.isNotEmpty)
            cursor,
    ];
    if (orFilters.isNotEmpty) {
      filter = filter.or(orFilters.join(','));
    }

    final rows = await filter
        .order('created_at', ascending: false)
        .order('id', ascending: false)
        .limit(limit);
    return rows.map<UserModel>(UserModel.fromJson).toList();
  }

  Future<List<ChallengeModel>> fetchChallenges({int limit = 100}) async {
    final rows = await _db
        .from('challenges')
        .select()
        .order('participant_count', ascending: false)
        .limit(limit);
    return rows.map<ChallengeModel>(ChallengeModel.fromJson).toList();
  }

  Future<List<BlockedKeyword>> fetchBlockedKeywords() async {
    final rows = await _db
        .from('blocked_keywords')
        .select()
        .order('created_at', ascending: false);
    return rows.map<BlockedKeyword>(BlockedKeyword.fromJson).toList();
  }

  Future<List<AdminLog>> fetchLogs({int limit = 200}) async {
    final rows = await _db
        .from('admin_logs')
        .select()
        .order('created_at', ascending: false)
        .limit(limit);
    return rows.map<AdminLog>(AdminLog.fromJson).toList();
  }

  // ------------------------------------------------------------------
  // Mutations (all go through SECURITY DEFINER RPCs)
  // ------------------------------------------------------------------

  Future<void> banUser(String userId, {String? reason}) =>
      _call('fn_ban_user', {
        'p_user_id': userId,
        if (reason != null)
          'p_reason': InputSanitizer.sanitizeText(reason, maxLength: 280),
      });

  Future<void> unbanUser(String userId) =>
      _call('fn_unban_user', {'p_user_id': userId});

  Future<void> stopChallenge(String challengeId, {String? reason}) =>
      _call('fn_stop_challenge', {
        'p_challenge_id': challengeId,
        if (reason != null)
          'p_reason': InputSanitizer.sanitizeText(reason, maxLength: 280),
      });

  Future<void> unstopChallenge(String challengeId) =>
      _call('fn_unstop_challenge', {'p_challenge_id': challengeId});

  Future<void> blockKeyword(String keyword, {String? reason}) {
    final cleaned = InputSanitizer.sanitizeChallengeKeyword(keyword);
    if (cleaned.isEmpty) {
      throw AdminException(
        'Keyword must be 3–30 chars: letters, numbers, "_".',
      );
    }
    return _call('fn_block_keyword', {
      'p_keyword': cleaned,
      if (reason != null)
        'p_reason': InputSanitizer.sanitizeText(reason, maxLength: 280),
    });
  }

  Future<void> unblockKeyword(String keyword) {
    final cleaned = InputSanitizer.sanitizeChallengeKeyword(keyword);
    if (cleaned.isEmpty) {
      throw AdminException('Invalid keyword');
    }
    return _call('fn_unblock_keyword', {'p_keyword': cleaned});
  }

  Future<void> deletePost(String postId, {String? reason}) =>
      _call('fn_admin_delete_post', {
        'p_post_id': postId,
        if (reason != null)
          'p_reason': InputSanitizer.sanitizeText(reason, maxLength: 280),
      });

  // ------------------------------------------------------------------
  // Internals
  // ------------------------------------------------------------------

  Future<void> _call(String fn, Map<String, dynamic> params) async {
    try {
      await _db.rpc(fn, params: params);
    } on PostgrestException catch (e) {
      throw AdminException(e.message);
    } catch (e) {
      throw AdminException('Admin action failed: $e');
    }
  }
}

class AdminCursor {
  final DateTime createdAt;
  final String id;

  const AdminCursor({required this.createdAt, required this.id});
}

class AdminCursorCodec {
  AdminCursorCodec._();

  static String encode({required DateTime createdAt, required String id}) {
    final json = {
      'created_at': createdAt.toUtc().toIso8601String(),
      'id': id,
    };
    return base64UrlEncode(utf8.encode(jsonEncode(json)));
  }

  static AdminCursor decode(String cursor) {
    final raw = utf8.decode(base64Url.decode(cursor));
    final json = jsonDecode(raw) as Map<String, dynamic>;
    return AdminCursor(
      createdAt: DateTime.parse(json['created_at'] as String),
      id: json['id'] as String,
    );
  }
}
