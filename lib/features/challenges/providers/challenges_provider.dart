import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_client.dart';
import '../../../shared/models/post_model.dart';
import '../data/challenge_models.dart';
import '../data/challenges_repository.dart';

final challengesRepositoryProvider = Provider<ChallengesRepository>((ref) {
  return ChallengesRepository();
});

final challengeDetailProvider =
    FutureProvider.family<ChallengeDefinitionModel, String>((ref, challengeId) {
  return ref.watch(challengesRepositoryProvider).fetchChallenge(challengeId);
});

final discoverableChallengesProvider =
    FutureProvider<List<ChallengeDefinitionModel>>((ref) {
  return ref.watch(challengesRepositoryProvider).fetchDiscoverableChallenges();
});

class ChallengeDiscoveryFilter {
  final ChallengeDefinitionStatus? status;
  final String? category;
  final bool endingSoon;
  final int limit;

  const ChallengeDiscoveryFilter({
    this.status,
    this.category,
    this.endingSoon = false,
    this.limit = 50,
  });

  @override
  bool operator ==(Object other) =>
      other is ChallengeDiscoveryFilter &&
      other.status == status &&
      other.category == category &&
      other.endingSoon == endingSoon &&
      other.limit == limit;

  @override
  int get hashCode => Object.hash(status, category, endingSoon, limit);
}

final unifiedChallengesProvider = StreamProvider.family<
    List<ChallengeDefinitionModel>, ChallengeDiscoveryFilter>((ref, filter) {
  return _watchChallengeDiscovery(ref, filter);
});

final trendingChallengesProvider =
    StreamProvider<List<ChallengeDefinitionModel>>((ref) {
  return _watchChallengeDiscovery(
    ref,
    const ChallengeDiscoveryFilter(
      status: ChallengeDefinitionStatus.active,
      limit: 10,
    ),
  );
});

Stream<List<ChallengeDefinitionModel>> _watchChallengeDiscovery(
  Ref ref,
  ChallengeDiscoveryFilter filter,
) {
  final repository = ref.watch(challengesRepositoryProvider);
  final controller = StreamController<List<ChallengeDefinitionModel>>();
  var disposed = false;

  Future<void> emit() async {
    try {
      final items = await repository.fetchUnifiedChallenges(
        status: filter.status,
        category: filter.category,
        endingSoon: filter.endingSoon,
        limit: filter.limit,
      );
      if (!disposed && !controller.isClosed) {
        controller.add(items);
      }
    } catch (e, st) {
      if (!disposed && !controller.isClosed) {
        controller.addError(e, st);
      }
    }
  }

  unawaited(emit());

  final channel = SupabaseService.client
      .channel('challenge_definitions_discovery_${filter.hashCode.abs()}')
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'challenge_definitions',
        callback: (_) => unawaited(emit()),
      )
      .subscribe();

  ref.onDispose(() {
    disposed = true;
    unawaited(SupabaseService.client.removeChannel(channel));
    unawaited(controller.close());
  });

  return controller.stream;
}

final challengeSearchProvider = FutureProvider.autoDispose
    .family<List<ChallengeDefinitionModel>, String>((ref, query) {
  return ref.watch(challengesRepositoryProvider).searchChallenges(query);
});

final challengeParticipantsProvider =
    FutureProvider.family<List<ChallengeParticipantModel>, String>(
        (ref, challengeId) {
  return ref.watch(challengesRepositoryProvider).fetchParticipants(challengeId);
});

final myChallengeParticipantProvider =
    FutureProvider.family<ChallengeParticipantModel?, String>(
        (ref, challengeId) {
  return ref
      .watch(challengesRepositoryProvider)
      .fetchMyParticipant(challengeId);
});

final challengeSubmissionsProvider =
    FutureProvider.family<List<ChallengeSubmissionModel>, String>(
        (ref, challengeId) {
  return ref.watch(challengesRepositoryProvider).fetchSubmissions(challengeId);
});

final challengeVotesProvider =
    FutureProvider.family<Set<String>, String>((ref, challengeId) {
  return ref.watch(challengesRepositoryProvider).fetchMyVotes(challengeId);
});

final challengeCallsProvider = FutureProvider<List<ChallengeCallModel>>((ref) {
  return ref.watch(challengesRepositoryProvider).fetchCalls();
});

final linkedHashtagPostsProvider =
    FutureProvider.family<List<PostModel>, String>((ref, hashtagKeyword) {
  return ref
      .watch(challengesRepositoryProvider)
      .fetchLinkedHashtagPosts(hashtagKeyword);
});

class ChallengeActionState {
  final bool loading;
  final String? error;

  const ChallengeActionState({this.loading = false, this.error});
}

class JoinChallengeController extends StateNotifier<ChallengeActionState> {
  JoinChallengeController(this._repository, this._ref, this._challengeId)
      : super(const ChallengeActionState());

  final ChallengesRepository _repository;
  final Ref _ref;
  final String _challengeId;

  Future<bool> join() async {
    if (state.loading) return false;
    state = const ChallengeActionState(loading: true);
    try {
      await _repository.joinChallenge(_challengeId);
      _ref.invalidate(challengeParticipantsProvider(_challengeId));
      _ref.invalidate(myChallengeParticipantProvider(_challengeId));
      _ref.invalidate(trendingChallengesProvider);
      _ref.invalidate(unifiedChallengesProvider);
      state = const ChallengeActionState();
      return true;
    } catch (e) {
      state = ChallengeActionState(error: e.toString());
      return false;
    }
  }
}

final joinChallengeProvider = StateNotifierProvider.family<
    JoinChallengeController, ChallengeActionState, String>(
  (ref, challengeId) => JoinChallengeController(
    ref.watch(challengesRepositoryProvider),
    ref,
    challengeId,
  ),
);

class SubmitProofController extends StateNotifier<ChallengeActionState> {
  SubmitProofController(this._repository, this._ref, this._challengeId)
      : super(const ChallengeActionState());

  final ChallengesRepository _repository;
  final Ref _ref;
  final String _challengeId;

  Future<bool> submit({
    required String participantId,
    required List<File> mediaFiles,
    String? caption,
  }) async {
    if (state.loading) return false;
    state = const ChallengeActionState(loading: true);
    try {
      await _repository.submitProof(
        challengeId: _challengeId,
        participantId: participantId,
        mediaFiles: mediaFiles,
        caption: caption,
      );
      _ref.invalidate(challengeSubmissionsProvider(_challengeId));
      _ref.invalidate(challengeParticipantsProvider(_challengeId));
      _ref.invalidate(myChallengeParticipantProvider(_challengeId));
      _ref.invalidate(trendingChallengesProvider);
      _ref.invalidate(unifiedChallengesProvider);
      state = const ChallengeActionState();
      return true;
    } catch (e) {
      state = ChallengeActionState(error: e.toString());
      return false;
    }
  }
}

final submitProofProvider = StateNotifierProvider.family<SubmitProofController,
    ChallengeActionState, String>(
  (ref, challengeId) => SubmitProofController(
    ref.watch(challengesRepositoryProvider),
    ref,
    challengeId,
  ),
);

class CreateChallengeState extends ChallengeActionState {
  final ChallengeDefinitionModel? created;

  const CreateChallengeState({
    super.loading,
    super.error,
    this.created,
  });
}

class CreateChallengeController extends StateNotifier<CreateChallengeState> {
  CreateChallengeController(this._repository)
      : super(const CreateChallengeState());

  final ChallengesRepository _repository;

  Future<ChallengeDefinitionModel?> create({
    required String title,
    String? description,
    String? rulesText,
    required ChallengeProofType proofType,
    String? category,
    File? coverFile,
    required DateTime startsAt,
    required DateTime endsAt,
    required String hashtag,
    int? maxParticipants,
    String? prizeDescription,
  }) async {
    if (state.loading) return null;
    state = const CreateChallengeState(loading: true);
    try {
      final coverUrl = coverFile == null
          ? null
          : await _repository.uploadMedia(coverFile, mediaType: 'image');
      final created = await _repository.createChallenge(
        title: title,
        description: description,
        rulesText: rulesText,
        proofType: proofType,
        category: category,
        coverUrl: coverUrl,
        startsAt: startsAt,
        endsAt: endsAt,
        hashtag: hashtag,
        maxParticipants: maxParticipants,
        prizeDescription: prizeDescription,
      );
      await _repository.activateChallenge(created.id);
      final active = await _repository.fetchChallenge(created.id);
      state = CreateChallengeState(created: active);
      return active;
    } catch (e) {
      state = CreateChallengeState(error: e.toString());
      return null;
    }
  }
}

final createChallengeProvider =
    StateNotifierProvider<CreateChallengeController, CreateChallengeState>(
        (ref) {
  return CreateChallengeController(ref.watch(challengesRepositoryProvider));
});

Future<void> voteForChallengeSubmission(
  Ref ref, {
  required String challengeId,
  required String submissionId,
}) async {
  await ref.read(challengesRepositoryProvider).voteForSubmission(submissionId);
  ref.invalidate(challengeSubmissionsProvider(challengeId));
  ref.invalidate(challengeVotesProvider(challengeId));
}

Future<void> respondToChallengeCall(
  Ref ref, {
  required ChallengeCallModel call,
  required ChallengeCallStatus status,
}) async {
  await ref.read(challengesRepositoryProvider).respondToCall(call, status);
  ref.invalidate(challengeCallsProvider);
  ref.invalidate(challengeParticipantsProvider(call.challengeId));
  ref.invalidate(myChallengeParticipantProvider(call.challengeId));
}
