class UserModel {
  final String id;
  final String username;
  final String? displayName;
  final String? bio;
  final String? websiteUrl;
  final String? avatarUrl;
  final bool isPrivate;
  final int postCount;
  final int challengeCount;
  final int followersCount;
  final int followingCount;
  final DateTime? lastActiveAt;
  final DateTime createdAt;
  final bool isAdmin;
  final bool isBanned;
  final String? bannedReason;
  final DateTime? bannedAt;
  final String? pinnedPostId;
  final int totalChallengeWins;
  final Map<String, bool> notificationPreferences;
  final List<String> interests;
  final bool onboardingComplete;
  final DateTime? deletionScheduledAt;

  const UserModel({
    required this.id,
    required this.username,
    this.displayName,
    this.bio,
    this.websiteUrl,
    this.avatarUrl,
    this.isPrivate = false,
    this.postCount = 0,
    this.challengeCount = 0,
    this.followersCount = 0,
    this.followingCount = 0,
    this.lastActiveAt,
    required this.createdAt,
    this.isAdmin = false,
    this.isBanned = false,
    this.bannedReason,
    this.bannedAt,
    this.pinnedPostId,
    this.totalChallengeWins = 0,
    this.notificationPreferences = const {},
    this.interests = const [],
    this.onboardingComplete = false,
    this.deletionScheduledAt,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) => UserModel(
        id: json['id'] as String,
        username: json['username'] as String,
        displayName: json['display_name'] as String?,
        bio: json['bio'] as String?,
        websiteUrl: json['website_url'] as String?,
        avatarUrl: json['avatar_url'] as String?,
        isPrivate: (json['is_private'] as bool?) ?? false,
        postCount: (json['post_count'] as int?) ?? 0,
        challengeCount: (json['challenge_count'] as int?) ?? 0,
        followersCount: (json['followers_count'] as int?) ?? 0,
        followingCount: (json['following_count'] as int?) ?? 0,
        lastActiveAt: json['last_active_at'] != null
            ? DateTime.parse(json['last_active_at'] as String)
            : null,
        createdAt: DateTime.parse(json['created_at'] as String),
        isAdmin: (json['is_admin'] as bool?) ?? false,
        isBanned: (json['is_banned'] as bool?) ?? false,
        bannedReason: json['banned_reason'] as String?,
        bannedAt: json['banned_at'] != null
            ? DateTime.parse(json['banned_at'] as String)
            : null,
        pinnedPostId: json['pinned_post_id'] as String?,
        totalChallengeWins: (json['total_challenge_wins'] as int?) ?? 0,
        notificationPreferences:
            _notificationPreferences(json['notification_preferences']),
        interests:
            (json['interests'] as List<dynamic>? ?? const []).cast<String>(),
        onboardingComplete: (json['onboarding_complete'] as bool?) ?? false,
        deletionScheduledAt: json['deletion_scheduled_at'] != null
            ? DateTime.parse(json['deletion_scheduled_at'] as String)
            : null,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'display_name': displayName,
        'bio': bio,
        'website_url': websiteUrl,
        'avatar_url': avatarUrl,
        'is_private': isPrivate,
        'post_count': postCount,
        'challenge_count': challengeCount,
        'followers_count': followersCount,
        'following_count': followingCount,
        'last_active_at': lastActiveAt?.toIso8601String(),
        'created_at': createdAt.toIso8601String(),
        'is_admin': isAdmin,
        'is_banned': isBanned,
        'banned_reason': bannedReason,
        'banned_at': bannedAt?.toIso8601String(),
        'pinned_post_id': pinnedPostId,
        'total_challenge_wins': totalChallengeWins,
        'notification_preferences': notificationPreferences,
        'interests': interests,
        'onboarding_complete': onboardingComplete,
        'deletion_scheduled_at': deletionScheduledAt?.toIso8601String(),
      };

  UserModel copyWith({
    String? username,
    String? displayName,
    String? bio,
    String? websiteUrl,
    bool clearWebsiteUrl = false,
    String? avatarUrl,
    bool? isPrivate,
    int? postCount,
    int? challengeCount,
    int? followersCount,
    int? followingCount,
    DateTime? lastActiveAt,
    bool? isAdmin,
    bool? isBanned,
    String? bannedReason,
    DateTime? bannedAt,
    String? pinnedPostId,
    int? totalChallengeWins,
    Map<String, bool>? notificationPreferences,
    List<String>? interests,
    bool? onboardingComplete,
    DateTime? deletionScheduledAt,
    bool clearDeletionScheduledAt = false,
  }) =>
      UserModel(
        id: id,
        username: username ?? this.username,
        displayName: displayName ?? this.displayName,
        bio: bio ?? this.bio,
        websiteUrl: clearWebsiteUrl ? null : (websiteUrl ?? this.websiteUrl),
        avatarUrl: avatarUrl ?? this.avatarUrl,
        isPrivate: isPrivate ?? this.isPrivate,
        postCount: postCount ?? this.postCount,
        challengeCount: challengeCount ?? this.challengeCount,
        followersCount: followersCount ?? this.followersCount,
        followingCount: followingCount ?? this.followingCount,
        lastActiveAt: lastActiveAt ?? this.lastActiveAt,
        createdAt: createdAt,
        isAdmin: isAdmin ?? this.isAdmin,
        isBanned: isBanned ?? this.isBanned,
        bannedReason: bannedReason ?? this.bannedReason,
        bannedAt: bannedAt ?? this.bannedAt,
        pinnedPostId: pinnedPostId ?? this.pinnedPostId,
        totalChallengeWins: totalChallengeWins ?? this.totalChallengeWins,
        notificationPreferences:
            notificationPreferences ?? this.notificationPreferences,
        interests: interests ?? this.interests,
        onboardingComplete: onboardingComplete ?? this.onboardingComplete,
        deletionScheduledAt: clearDeletionScheduledAt
            ? null
            : (deletionScheduledAt ?? this.deletionScheduledAt),
      );

  static Map<String, bool> _notificationPreferences(dynamic raw) {
    if (raw is! Map) return const {};
    final out = <String, bool>{};
    for (final entry in raw.entries) {
      if (entry.key is String && entry.value is bool) {
        out[entry.key as String] = entry.value as bool;
      }
    }
    return out;
  }
}
