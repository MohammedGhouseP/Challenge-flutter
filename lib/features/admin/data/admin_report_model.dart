enum AdminReportTargetType { post, comment, user, message }

enum AdminReportStatus { pending, resolved, dismissed }

class AdminReportModel {
  final String id;
  final String reporterId;
  final String reporterUsername;
  final AdminReportTargetType targetType;
  final String targetId;
  final String reason;
  final AdminReportStatus status;
  final DateTime createdAt;
  final String? resolvedBy;
  final DateTime? resolvedAt;
  final String? resolutionAction;
  final String? adminNote;

  const AdminReportModel({
    required this.id,
    required this.reporterId,
    required this.reporterUsername,
    required this.targetType,
    required this.targetId,
    required this.reason,
    required this.status,
    required this.createdAt,
    this.resolvedBy,
    this.resolvedAt,
    this.resolutionAction,
    this.adminNote,
  });

  factory AdminReportModel.fromJson(Map<String, dynamic> json) {
    final reporter = json['reporter'];
    final joinedUsername =
        reporter is Map ? reporter['username'] as String? : null;

    return AdminReportModel(
      id: json['id'] as String,
      reporterId: json['reporter_id'] as String,
      reporterUsername:
          json['reporter_username'] as String? ?? joinedUsername ?? 'unknown',
      targetType: _targetTypeFromString(json['target_type'] as String),
      targetId: json['target_id'] as String,
      reason: json['reason'] as String,
      status: _statusFromString(json['status'] as String),
      createdAt: DateTime.parse(json['created_at'] as String),
      resolvedBy: json['resolved_by'] as String?,
      resolvedAt: json['resolved_at'] == null
          ? null
          : DateTime.parse(json['resolved_at'] as String),
      resolutionAction: json['resolution_action'] as String?,
      adminNote: json['admin_note'] as String?,
    );
  }

  static AdminReportTargetType _targetTypeFromString(String value) =>
      AdminReportTargetType.values.firstWhere(
        (type) => type.name == value,
        orElse: () => AdminReportTargetType.post,
      );

  static AdminReportStatus _statusFromString(String value) =>
      AdminReportStatus.values.firstWhere(
        (status) => status.name == value,
        orElse: () => AdminReportStatus.pending,
      );
}
