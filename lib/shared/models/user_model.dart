class UserModel {
  final String id;
  final String username;
  final String? displayName;
  final String? bio;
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

  const UserModel({
    required this.id,
    required this.username,
    this.displayName,
    this.bio,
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
  });

  factory UserModel.fromJson(Map<String, dynamic> json) => UserModel(
        id: json['id'] as String,
        username: json['username'] as String,
        displayName: json['display_name'] as String?,
        bio: json['bio'] as String?,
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
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'display_name': displayName,
        'bio': bio,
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
      };

  UserModel copyWith({
    String? username,
    String? displayName,
    String? bio,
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
  }) =>
      UserModel(
        id: id,
        username: username ?? this.username,
        displayName: displayName ?? this.displayName,
        bio: bio ?? this.bio,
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
      );
}
