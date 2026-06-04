enum ChallengeStage { growing, trending }

class ChallengeModel {
  final String id;
  final String keyword;
  final int participantCount;
  final ChallengeStage stage;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isStopped;
  final String? stoppedReason;
  final DateTime? stoppedAt;

  const ChallengeModel({
    required this.id,
    required this.keyword,
    this.participantCount = 0,
    this.stage = ChallengeStage.growing,
    required this.createdAt,
    required this.updatedAt,
    this.isStopped = false,
    this.stoppedReason,
    this.stoppedAt,
  });

  factory ChallengeModel.fromJson(Map<String, dynamic> json) => ChallengeModel(
        id: json['id'] as String,
        keyword: json['keyword'] as String,
        participantCount: (json['participant_count'] as int?) ?? 0,
        stage: _stageFromString(json['stage'] as String? ?? 'growing'),
        createdAt: DateTime.parse(json['created_at'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
        isStopped: (json['is_stopped'] as bool?) ?? false,
        stoppedReason: json['stopped_reason'] as String?,
        stoppedAt: json['stopped_at'] != null
            ? DateTime.parse(json['stopped_at'] as String)
            : null,
      );

  static ChallengeStage _stageFromString(String s) => ChallengeStage.values
      .firstWhere((e) => e.name == s, orElse: () => ChallengeStage.growing);
}
