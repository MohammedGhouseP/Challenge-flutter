import '../../../shared/models/user_model.dart';

enum ChallengeProofType { photo, video, text, any }

enum ChallengeDefinitionStatus { draft, active, voting, completed, stopped }

enum ChallengeParticipantStatus { joined, submitted, withdrew, winner }

enum ChallengeSubmissionStatus { pending, accepted, rejected }

enum ChallengeCallStatus { pending, accepted, declined, expired }

class ChallengeDefinitionModel {
  final String id;
  final String creatorId;
  final String title;
  final String? description;
  final String? rulesText;
  final ChallengeProofType proofType;
  final String? category;
  final String? coverUrl;
  final DateTime startsAt;
  final DateTime endsAt;
  final String hashtag;
  final String? hashtagKeyword;
  final ChallengeDefinitionStatus status;
  final int? maxParticipants;
  final String? prizeDescription;
  final String? winnerSubmissionId;
  final DateTime? completedAt;
  final ChallengeSubmissionModel? winnerSubmission;
  final double discoveryScore;
  final int participantCount;
  final int submissionCount;
  final DateTime createdAt;
  final UserModel? creator;

  const ChallengeDefinitionModel({
    required this.id,
    required this.creatorId,
    required this.title,
    this.description,
    this.rulesText,
    required this.proofType,
    this.category,
    this.coverUrl,
    required this.startsAt,
    required this.endsAt,
    required this.hashtag,
    this.hashtagKeyword,
    required this.status,
    this.maxParticipants,
    this.prizeDescription,
    this.winnerSubmissionId,
    this.completedAt,
    this.winnerSubmission,
    this.discoveryScore = 0,
    this.participantCount = 0,
    this.submissionCount = 0,
    required this.createdAt,
    this.creator,
  });

  bool get isJoinable =>
      status == ChallengeDefinitionStatus.active &&
      DateTime.now().isAfter(startsAt) &&
      DateTime.now().isBefore(endsAt);

  factory ChallengeDefinitionModel.fromJson(Map<String, dynamic> json) {
    return ChallengeDefinitionModel(
      id: json['id'] as String,
      creatorId: json['creator_id'] as String,
      title: json['title'] as String,
      description: json['description'] as String?,
      rulesText: json['rules_text'] as String?,
      proofType: _enumValue(
        ChallengeProofType.values,
        json['proof_type'] as String? ?? 'any',
        ChallengeProofType.any,
      ),
      category: json['category'] as String?,
      coverUrl: json['cover_url'] as String?,
      startsAt: DateTime.parse(json['starts_at'] as String),
      endsAt: DateTime.parse(json['ends_at'] as String),
      hashtag: json['hashtag'] as String,
      hashtagKeyword: json['hashtag_keyword'] as String?,
      status: _enumValue(
        ChallengeDefinitionStatus.values,
        json['status'] as String? ?? 'draft',
        ChallengeDefinitionStatus.draft,
      ),
      maxParticipants: json['max_participants'] as int?,
      prizeDescription: json['prize_description'] as String?,
      winnerSubmissionId: json['winner_submission_id'] as String?,
      completedAt: json['completed_at'] == null
          ? null
          : DateTime.parse(json['completed_at'] as String),
      winnerSubmission: json['winner_submission'] is Map
          ? ChallengeSubmissionModel.fromJson(
              Map<String, dynamic>.from(json['winner_submission'] as Map),
            )
          : null,
      discoveryScore: (json['discovery_score'] as num?)?.toDouble() ?? 0.0,
      participantCount: _count(json['participant_count']),
      submissionCount: _count(json['submission_count']),
      createdAt: DateTime.parse(json['created_at'] as String),
      creator: _profile(json['creator']),
    );
  }
}

class ChallengeParticipantModel {
  final String id;
  final String challengeId;
  final String userId;
  final DateTime joinedAt;
  final ChallengeParticipantStatus status;
  final UserModel? user;

  const ChallengeParticipantModel({
    required this.id,
    required this.challengeId,
    required this.userId,
    required this.joinedAt,
    required this.status,
    this.user,
  });

  factory ChallengeParticipantModel.fromJson(Map<String, dynamic> json) {
    return ChallengeParticipantModel(
      id: json['id'] as String,
      challengeId: json['challenge_id'] as String,
      userId: json['user_id'] as String,
      joinedAt: DateTime.parse(json['joined_at'] as String),
      status: _enumValue(
        ChallengeParticipantStatus.values,
        json['status'] as String? ?? 'joined',
        ChallengeParticipantStatus.joined,
      ),
      user: _profile(json['user']),
    );
  }
}

class ChallengeSubmissionModel {
  final String id;
  final String challengeId;
  final String participantId;
  final String userId;
  final List<String> mediaUrls;
  final String? caption;
  final DateTime submittedAt;
  final int voteCount;
  final int? finalRank;
  final ChallengeSubmissionStatus status;
  final UserModel? user;

  const ChallengeSubmissionModel({
    required this.id,
    required this.challengeId,
    required this.participantId,
    required this.userId,
    this.mediaUrls = const [],
    this.caption,
    required this.submittedAt,
    this.voteCount = 0,
    this.finalRank,
    required this.status,
    this.user,
  });

  factory ChallengeSubmissionModel.fromJson(Map<String, dynamic> json) {
    return ChallengeSubmissionModel(
      id: json['id'] as String,
      challengeId: json['challenge_id'] as String,
      participantId: json['participant_id'] as String,
      userId: json['user_id'] as String,
      mediaUrls:
          (json['media_urls'] as List<dynamic>? ?? const []).cast<String>(),
      caption: json['caption'] as String?,
      submittedAt: DateTime.parse(json['submitted_at'] as String),
      voteCount: (json['vote_count'] as num?)?.toInt() ?? 0,
      finalRank: (json['final_rank'] as num?)?.toInt(),
      status: _enumValue(
        ChallengeSubmissionStatus.values,
        json['status'] as String? ?? 'pending',
        ChallengeSubmissionStatus.pending,
      ),
      user: _profile(json['user']),
    );
  }
}

class ChallengeCallModel {
  final String id;
  final String fromUserId;
  final String toUserId;
  final String challengeId;
  final String? message;
  final ChallengeCallStatus status;
  final DateTime expiresAt;
  final DateTime createdAt;
  final UserModel? fromUser;
  final UserModel? toUser;
  final ChallengeDefinitionModel? challenge;

  const ChallengeCallModel({
    required this.id,
    required this.fromUserId,
    required this.toUserId,
    required this.challengeId,
    this.message,
    required this.status,
    required this.expiresAt,
    required this.createdAt,
    this.fromUser,
    this.toUser,
    this.challenge,
  });

  factory ChallengeCallModel.fromJson(Map<String, dynamic> json) {
    final rawChallenge = json['challenge'];
    return ChallengeCallModel(
      id: json['id'] as String,
      fromUserId: json['from_user'] as String,
      toUserId: json['to_user'] as String,
      challengeId: json['challenge_id'] as String,
      message: json['message'] as String?,
      status: _enumValue(
        ChallengeCallStatus.values,
        json['status'] as String? ?? 'pending',
        ChallengeCallStatus.pending,
      ),
      expiresAt: DateTime.parse(json['expires_at'] as String),
      createdAt: DateTime.parse(json['created_at'] as String),
      fromUser: _profile(json['from_profile']),
      toUser: _profile(json['to_profile']),
      challenge: rawChallenge is Map
          ? ChallengeDefinitionModel.fromJson(
              Map<String, dynamic>.from(rawChallenge),
            )
          : null,
    );
  }
}

T _enumValue<T extends Enum>(List<T> values, String name, T fallback) {
  return values.firstWhere(
    (value) => value.name == name,
    orElse: () => fallback,
  );
}

UserModel? _profile(dynamic raw) {
  if (raw is Map) {
    return UserModel.fromJson(Map<String, dynamic>.from(raw));
  }
  return null;
}

int _count(dynamic raw) {
  if (raw is num) return raw.toInt();
  if (raw is Map && raw['count'] is num) {
    return (raw['count'] as num).toInt();
  }
  if (raw is List && raw.isNotEmpty) {
    return _count(raw.first);
  }
  return 0;
}
