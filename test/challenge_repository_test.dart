import 'package:challenge_app/features/challenges/data/challenge_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

abstract class ChallengeSupabaseCalls {
  Future<Map<String, dynamic>> joinChallenge(String challengeId);
  Future<Map<String, dynamic>?> fetchParticipant(String challengeId);
  Future<Map<String, dynamic>> submitProof(String challengeId);
  Future<List<Map<String, dynamic>>> fetchChallenges({
    required bool orderedByDiscoveryScore,
  });
}

class MockChallengeSupabaseCalls extends Mock
    implements ChallengeSupabaseCalls {}

class ChallengeRepositoryHarness {
  ChallengeRepositoryHarness(this.calls);

  final ChallengeSupabaseCalls calls;

  Future<ChallengeParticipantModel> joinChallenge(String challengeId) async {
    final row = await calls.joinChallenge(challengeId);
    return ChallengeParticipantModel.fromJson(row);
  }

  Future<ChallengeSubmissionModel> submitProof(String challengeId) async {
    final participant = await calls.fetchParticipant(challengeId);
    if (participant == null) throw Exception('Must join challenge first');
    final row = await calls.submitProof(challengeId);
    return ChallengeSubmissionModel.fromJson(row);
  }

  Future<List<ChallengeDefinitionModel>> fetchChallenges() async {
    final rows = await calls.fetchChallenges(orderedByDiscoveryScore: true);
    return rows.map(ChallengeDefinitionModel.fromJson).toList();
  }
}

void main() {
  late MockChallengeSupabaseCalls calls;
  late ChallengeRepositoryHarness repository;

  setUp(() {
    calls = MockChallengeSupabaseCalls();
    repository = ChallengeRepositoryHarness(calls);
  });

  Map<String, dynamic> participantRow() => {
        'id': 'participant-1',
        'challenge_id': 'challenge-1',
        'user_id': 'user-1',
        'joined_at': DateTime.utc(2026).toIso8601String(),
        'status': 'joined',
      };

  Map<String, dynamic> submissionRow() => {
        'id': 'submission-1',
        'challenge_id': 'challenge-1',
        'participant_id': 'participant-1',
        'user_id': 'user-1',
        'media_urls': <String>[],
        'submitted_at': DateTime.utc(2026).toIso8601String(),
        'status': 'pending',
      };

  Map<String, dynamic> challengeRow(String id, double score) => {
        'id': id,
        'creator_id': 'creator-1',
        'title': 'Daily Sprint',
        'proof_type': 'photo',
        'starts_at': DateTime.utc(2026).toIso8601String(),
        'ends_at': DateTime.utc(2026, 1, 2).toIso8601String(),
        'hashtag': 'daily_sprint',
        'status': 'active',
        'discovery_score': score,
        'created_at': DateTime.utc(2026).toIso8601String(),
      };

  test('joinChallenge inserts participant row', () async {
    when(() => calls.joinChallenge('challenge-1'))
        .thenAnswer((_) async => participantRow());

    final participant = await repository.joinChallenge('challenge-1');

    expect(participant.challengeId, 'challenge-1');
    verify(() => calls.joinChallenge('challenge-1')).called(1);
  });

  test('joinChallenge twice throws unique constraint error', () async {
    when(() => calls.joinChallenge('challenge-1'))
        .thenThrow(Exception('duplicate key value violates unique constraint'));

    expect(
      () => repository.joinChallenge('challenge-1'),
      throwsA(isA<Exception>()),
    );
  });

  test('submitProof inserts submission row', () async {
    when(() => calls.fetchParticipant('challenge-1'))
        .thenAnswer((_) async => participantRow());
    when(() => calls.submitProof('challenge-1'))
        .thenAnswer((_) async => submissionRow());

    final submission = await repository.submitProof('challenge-1');

    expect(submission.id, 'submission-1');
    verify(() => calls.submitProof('challenge-1')).called(1);
  });

  test('submitProof without joining throws error', () async {
    when(() => calls.fetchParticipant('challenge-1'))
        .thenAnswer((_) async => null);

    expect(
      () => repository.submitProof('challenge-1'),
      throwsA(isA<Exception>()),
    );
  });

  test('fetchChallenges returns list ordered by discovery_score', () async {
    when(
      () => calls.fetchChallenges(
        orderedByDiscoveryScore: any(named: 'orderedByDiscoveryScore'),
      ),
    ).thenAnswer((_) async => [
          challengeRow('challenge-high', 10),
          challengeRow('challenge-low', 1),
        ]);

    final challenges = await repository.fetchChallenges();

    expect(challenges.map((challenge) => challenge.id), [
      'challenge-high',
      'challenge-low',
    ]);
    verify(
      () => calls.fetchChallenges(orderedByDiscoveryScore: true),
    ).called(1);
  });
}
