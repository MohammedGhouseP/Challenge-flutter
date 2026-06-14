import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/analytics/analytics_service.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../core/utils/input_sanitizer.dart';
import '../../../shared/models/post_model.dart';
import '../../../shared/models/user_model.dart';
import '../../../shared/utils/search_utils.dart';
import '../../create/data/create_repository.dart';
import 'challenge_models.dart';

class ChallengesException implements Exception {
  final String message;

  const ChallengesException(this.message);

  @override
  String toString() => message;
}

class ChallengesRepository {
  ChallengesRepository({CreateRepository? uploadRepository})
      : _uploadRepository = uploadRepository ?? CreateRepository();

  final CreateRepository _uploadRepository;

  SupabaseClient get _db => SupabaseService.client;
  String? get _uid => SupabaseService.currentUserId;

  static const _challengeSelect = '*, '
      'creator:profiles!challenge_definitions_creator_id_fkey(*), '
      'winner_submission:challenge_submissions!challenge_definitions_winner_submission_id_fkey('
      '*, user:profiles!challenge_submissions_user_id_fkey(*)'
      '), '
      'participant_count:challenge_participants!challenge_participants_challenge_id_fkey(count), '
      'submission_count:challenge_submissions!challenge_submissions_challenge_id_fkey(count)';
  static const _postSelect = '*, profiles:user_id (*), '
      'post_tags!post_tags_post_id_fkey('
      'tagged_user:profiles!post_tags_tagged_user_id_fkey(*)'
      ')';

  static final _publicStatuses = [
    ChallengeDefinitionStatus.active.name,
    ChallengeDefinitionStatus.voting.name,
    ChallengeDefinitionStatus.completed.name,
  ];

  Future<ChallengeDefinitionModel> fetchChallenge(String challengeId) async {
    try {
      final row = await _db
          .from('challenge_definitions')
          .select(_challengeSelect)
          .eq('id', challengeId)
          .single();
      return ChallengeDefinitionModel.fromJson(row);
    } on PostgrestException catch (e) {
      throw ChallengesException(e.message);
    }
  }

  Future<List<ChallengeDefinitionModel>> fetchDiscoverableChallenges({
    int limit = 12,
  }) async {
    return fetchUnifiedChallenges(limit: limit);
  }

  Future<List<ChallengeDefinitionModel>> fetchUnifiedChallenges({
    ChallengeDefinitionStatus? status,
    String? category,
    bool endingSoon = false,
    int limit = 50,
  }) async {
    try {
      var query = _db.from('challenge_definitions').select(_challengeSelect);

      if (endingSoon) {
        final now = DateTime.now().toUtc();
        query = query
            .eq('status', ChallengeDefinitionStatus.active.name)
            .gte('ends_at', now.toIso8601String())
            .lte(
              'ends_at',
              now.add(const Duration(hours: 72)).toIso8601String(),
            );
      } else if (status != null) {
        query = query.eq('status', status.name);
      } else {
        query = query.inFilter('status', _publicStatuses);
      }

      final cleanCategory = category?.trim();
      if (cleanCategory != null && cleanCategory.isNotEmpty) {
        query = query.ilike('category', cleanCategory);
      }

      final rows = await query
          .order('discovery_score', ascending: false)
          .order('ends_at', ascending: true)
          .limit(limit);

      return rows.map(ChallengeDefinitionModel.fromJson).toList();
    } on PostgrestException catch (e) {
      throw ChallengesException(e.message);
    }
  }

  Future<List<ChallengeDefinitionModel>> searchChallenges(
    String query, {
    int limit = 12,
  }) async {
    final clean = InputSanitizer.sanitizeText(query, maxLength: 80);
    if (clean.isEmpty) return const [];
    final raw = clean.startsWith('#') ? clean.substring(1) : clean;
    final safe = sanitizeSearchQuery(raw, maxLength: 80);
    if (safe.isEmpty) return const [];
    final pattern = '%$safe%';

    try {
      final rows = await _db
          .from('challenge_definitions')
          .select(_challengeSelect)
          .inFilter('status', _publicStatuses)
          .or(
            'title.ilike.$pattern,'
            'hashtag_keyword.ilike.$pattern,'
            'hashtag.ilike.$pattern',
          )
          .order('discovery_score', ascending: false)
          .limit(limit);
      return rows.map(ChallengeDefinitionModel.fromJson).toList();
    } on PostgrestException catch (e) {
      throw ChallengesException(e.message);
    }
  }

  Future<List<ChallengeDefinitionModel>> fetchRecentWinnerAnnouncements({
    int limit = 5,
  }) async {
    final uid = _uid;
    if (uid == null) return const [];

    final participantRows = await _db
        .from('challenge_participants')
        .select('challenge_id')
        .eq('user_id', uid)
        .neq('status', 'withdrew');
    final challengeIds = participantRows
        .map((row) => row['challenge_id'])
        .whereType<String>()
        .toSet()
        .toList();
    if (challengeIds.isEmpty) return const [];

    final since = DateTime.now()
        .toUtc()
        .subtract(const Duration(hours: 48))
        .toIso8601String();

    try {
      final rows = await _db
          .from('challenge_definitions')
          .select(_challengeSelect)
          .inFilter('id', challengeIds)
          .eq('status', ChallengeDefinitionStatus.completed.name)
          .gt('completed_at', since)
          .order('completed_at', ascending: false)
          .limit(limit);
      return rows.map(ChallengeDefinitionModel.fromJson).toList();
    } on PostgrestException catch (e) {
      throw ChallengesException(e.message);
    }
  }

  Future<List<ChallengeParticipantModel>> fetchParticipants(
    String challengeId,
  ) async {
    final rows = await _db
        .from('challenge_participants')
        .select('*, user:profiles!challenge_participants_user_id_fkey(*)')
        .eq('challenge_id', challengeId)
        .neq('status', 'withdrew')
        .order('joined_at');
    return rows.map(ChallengeParticipantModel.fromJson).toList();
  }

  Future<ChallengeParticipantModel?> fetchMyParticipant(
    String challengeId,
  ) async {
    final uid = _uid;
    if (uid == null) return null;
    final row = await _db
        .from('challenge_participants')
        .select('*, user:profiles!challenge_participants_user_id_fkey(*)')
        .eq('challenge_id', challengeId)
        .eq('user_id', uid)
        .maybeSingle();
    return row == null ? null : ChallengeParticipantModel.fromJson(row);
  }

  Future<ChallengeParticipantModel> joinChallenge(String challengeId) async {
    final uid = _requireUid();
    try {
      final row = await _db
          .from('challenge_participants')
          .insert({'challenge_id': challengeId, 'user_id': uid})
          .select('*, user:profiles!challenge_participants_user_id_fkey(*)')
          .single();
      await AnalyticsService.capture(
        'challenge_joined',
        properties: {'challenge_id': challengeId},
      );
      return ChallengeParticipantModel.fromJson(row);
    } on PostgrestException catch (e) {
      throw ChallengesException(e.message);
    }
  }

  Future<List<ChallengeSubmissionModel>> fetchSubmissions(
    String challengeId,
  ) async {
    final rows = await _db
        .from('challenge_submissions')
        .select('*, user:profiles!challenge_submissions_user_id_fkey(*)')
        .eq('challenge_id', challengeId)
        .order('submitted_at', ascending: false);
    return rows.map(ChallengeSubmissionModel.fromJson).toList();
  }

  Future<Set<String>> fetchMyVotes(String challengeId) async {
    final uid = _uid;
    if (uid == null) return const {};
    final rows = await _db
        .from('challenge_votes')
        .select(
          'submission_id, '
          'challenge_submissions!challenge_votes_submission_id_fkey!inner(challenge_id)',
        )
        .eq('voter_id', uid)
        .eq('challenge_submissions.challenge_id', challengeId);
    return rows.map((row) => row['submission_id'] as String).toSet();
  }

  Future<ChallengeSubmissionModel> submitProof({
    required String challengeId,
    required String participantId,
    required List<XFile> mediaFiles,
    String? caption,
  }) async {
    final uid = _requireUid();
    final uploaded = <String>[];
    for (final file in mediaFiles) {
      final result = await _uploadRepository.uploadOne(
        file,
        _mediaTypeFor(file),
      );
      uploaded.add(result.url);
    }

    final cleanCaption =
        caption == null ? null : InputSanitizer.sanitizeCaption(caption);
    try {
      final row = await _db
          .from('challenge_submissions')
          .insert({
            'challenge_id': challengeId,
            'participant_id': participantId,
            'user_id': uid,
            'media_urls': uploaded,
            'caption': cleanCaption == null || cleanCaption.isEmpty
                ? null
                : cleanCaption,
          })
          .select('*, user:profiles!challenge_submissions_user_id_fkey(*)')
          .single();
      await AnalyticsService.capture(
        'proof_submitted',
        properties: {'challenge_id': challengeId},
      );
      return ChallengeSubmissionModel.fromJson(row);
    } on PostgrestException catch (e) {
      throw ChallengesException(e.message);
    }
  }

  Future<void> voteForSubmission(String submissionId) async {
    final uid = _requireUid();
    try {
      await _db.from('challenge_votes').insert({
        'submission_id': submissionId,
        'voter_id': uid,
      });
    } on PostgrestException catch (e) {
      throw ChallengesException(e.message);
    }
  }

  Future<ChallengeDefinitionModel> createChallenge({
    required String title,
    String? description,
    String? rulesText,
    required ChallengeProofType proofType,
    String? category,
    String? coverUrl,
    required DateTime startsAt,
    required DateTime endsAt,
    required String hashtag,
    int? maxParticipants,
    String? prizeDescription,
  }) async {
    final uid = _requireUid();
    final cleanTitle = InputSanitizer.sanitizeText(title, maxLength: 120);
    if (cleanTitle.length < 3) {
      throw const ChallengesException('Title must be at least 3 characters');
    }
    if (!endsAt.isAfter(startsAt)) {
      throw const ChallengesException('End date must be after the start date');
    }

    try {
      final row = await _db
          .from('challenge_definitions')
          .insert({
            'creator_id': uid,
            'title': cleanTitle,
            'description': _clean(description, 2200),
            'rules_text': _clean(rulesText, 5000),
            'proof_type': proofType.name,
            'category': _clean(category, 60),
            'cover_url': coverUrl,
            'starts_at': startsAt.toUtc().toIso8601String(),
            'ends_at': endsAt.toUtc().toIso8601String(),
            'hashtag': slugify(hashtag),
            'hashtag_keyword': slugify(hashtag),
            'max_participants': maxParticipants,
            'prize_description': _clean(prizeDescription, 500),
          })
          .select(_challengeSelect)
          .single();
      await AnalyticsService.capture('challenge_created');
      return ChallengeDefinitionModel.fromJson(row);
    } on PostgrestException catch (e) {
      throw ChallengesException(e.message);
    }
  }

  Future<void> activateChallenge(String challengeId) async {
    return updateChallengeStatus(
      challengeId,
      ChallengeDefinitionStatus.active,
    );
  }

  Future<void> openChallengeVoting(String challengeId) async {
    try {
      await _db.rpc(
        'fn_open_challenge_voting',
        params: {'p_challenge_id': challengeId},
      );
    } on PostgrestException catch (e) {
      throw ChallengesException(e.message);
    }
  }

  Future<void> updateChallengeStatus(
    String challengeId,
    ChallengeDefinitionStatus status,
  ) async {
    try {
      await _db
          .from('challenge_definitions')
          .update({'status': status.name}).eq('id', challengeId);
    } on PostgrestException catch (e) {
      throw ChallengesException(e.message);
    }
  }

  Future<void> reviewSubmission(
    String submissionId,
    ChallengeSubmissionStatus status,
  ) async {
    if (status != ChallengeSubmissionStatus.accepted &&
        status != ChallengeSubmissionStatus.rejected) {
      throw const ChallengesException('Choose accept or reject');
    }
    try {
      await _db.rpc(
        'fn_review_challenge_submission',
        params: {
          'p_submission_id': submissionId,
          'p_status': status.name,
        },
      );
    } on PostgrestException catch (e) {
      throw ChallengesException(e.message);
    }
  }

  Future<String?> completeChallenge({
    required String challengeId,
    String? winnerSubmissionId,
  }) async {
    try {
      final result = await _db.rpc(
        'fn_complete_challenge',
        params: {
          'p_challenge_id': challengeId,
          'p_winner_submission_id': winnerSubmissionId,
        },
      );
      return result as String?;
    } on PostgrestException catch (e) {
      throw ChallengesException(e.message);
    }
  }

  Future<String> creatorSelectWinner({
    required String challengeId,
    required String submissionId,
  }) async {
    try {
      final result = await _db.rpc(
        'creator_select_winner',
        params: {
          'challenge_id': challengeId,
          'submission_id': submissionId,
        },
      );
      return result as String;
    } on PostgrestException catch (e) {
      throw ChallengesException(e.message);
    }
  }

  Future<String> uploadMedia(XFile file, {String? mediaType}) async {
    final result = await _uploadRepository.uploadOne(
      file,
      mediaType ?? _mediaTypeFor(file),
    );
    return result.url;
  }

  Future<List<ChallengeCallModel>> fetchCalls() async {
    final rows = await _db
        .from('challenge_calls')
        .select(
          '*, '
          'from_profile:profiles!challenge_calls_from_user_fkey(*), '
          'to_profile:profiles!challenge_calls_to_user_fkey(*), '
          'challenge:challenge_definitions!challenge_calls_challenge_id_fkey(*)',
        )
        .order('created_at', ascending: false);
    return rows.map(ChallengeCallModel.fromJson).toList();
  }

  Future<List<PostModel>> fetchLinkedHashtagPosts(
    String hashtagKeyword, {
    int limit = 12,
  }) async {
    final keyword = InputSanitizer.sanitizeChallengeKeyword(hashtagKeyword);
    if (keyword.isEmpty) return const [];
    try {
      final rows = await _db
          .from('posts')
          .select(_postSelect)
          .eq('challenge_keyword', keyword)
          .order('created_at', ascending: false)
          .limit(limit);
      return rows
          .map((row) => PostModel.fromJson(_normalizePost(row)))
          .toList();
    } on PostgrestException catch (e) {
      throw ChallengesException(e.message);
    }
  }

  Future<UserModel> findUserByUsername(String username) async {
    final clean = InputSanitizer.sanitizeUsername(username);
    if (clean.isEmpty) {
      throw const ChallengesException('Enter a valid username');
    }
    try {
      final row = await _db
          .from('profiles')
          .select()
          .eq('username', clean)
          .maybeSingle();
      if (row == null) throw const ChallengesException('User not found');
      return UserModel.fromJson(row);
    } on PostgrestException catch (e) {
      throw ChallengesException(e.message);
    }
  }

  Future<void> sendChallengeCall({
    required String challengeId,
    required String toUserId,
    String? message,
  }) async {
    final uid = _requireUid();
    try {
      await _db.from('challenge_calls').insert({
        'from_user': uid,
        'to_user': toUserId,
        'challenge_id': challengeId,
        'message': _clean(message, 500),
        'expires_at': DateTime.now()
            .add(const Duration(days: 7))
            .toUtc()
            .toIso8601String(),
      });
      try {
        await _db.rpc('insert_challenge_notification', params: {
          'p_recipient_id': toUserId,
          'p_type': 'challenge_call',
          'p_challenge_id': challengeId,
        });
      } catch (_) {}
      await AnalyticsService.capture('challenge_call_sent');
    } on PostgrestException catch (e) {
      throw ChallengesException(e.message);
    }
  }

  Future<void> respondToCall(
    ChallengeCallModel call,
    ChallengeCallStatus status,
  ) async {
    if (status != ChallengeCallStatus.accepted &&
        status != ChallengeCallStatus.declined) {
      throw const ChallengesException('Choose accept or decline');
    }
    try {
      await _db.rpc(
        'fn_respond_challenge_call',
        params: {
          'p_call_id': call.id,
          'p_status': status.name,
        },
      );
    } on PostgrestException catch (e) {
      throw ChallengesException(e.message);
    }
  }

  static String slugify(String value) {
    var slug = value.trim().toLowerCase().replaceFirst(RegExp(r'^#'), '');
    slug = slug.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    slug = slug.replaceAll(RegExp(r'_+'), '_');
    slug = slug.replaceAll(RegExp(r'^_+|_+$'), '');
    if (slug.length > 60) slug = slug.substring(0, 60);
    return slug;
  }

  String _requireUid() {
    final uid = _uid;
    if (uid == null) throw const ChallengesException('Not signed in');
    return uid;
  }

  String _mediaTypeFor(XFile file) {
    final path = (file.name.isNotEmpty ? file.name : file.path).toLowerCase();
    return path.endsWith('.mp4') ||
            path.endsWith('.mov') ||
            path.endsWith('.m4v') ||
            path.endsWith('.webm')
        ? 'video'
        : 'image';
  }

  String? _clean(String? value, int maxLength) {
    if (value == null) return null;
    final cleaned = InputSanitizer.sanitizeText(value, maxLength: maxLength);
    return cleaned.isEmpty ? null : cleaned;
  }

  Map<String, dynamic> _normalizePost(Map<String, dynamic> row) {
    final profile = row['profiles'];
    if (profile is List && profile.isNotEmpty) {
      row['profiles'] = profile.first;
    }
    return row;
  }
}
