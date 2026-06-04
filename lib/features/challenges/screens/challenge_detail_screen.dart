import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_text_styles.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../core/utils/helpers.dart';
import '../../../shared/models/post_model.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/avatar_widget.dart';
import '../data/challenge_models.dart';
import '../providers/challenges_provider.dart';

class StructuredChallengeDetailScreen extends ConsumerStatefulWidget {
  final String challengeId;

  const StructuredChallengeDetailScreen({
    super.key,
    required this.challengeId,
  });

  @override
  ConsumerState<StructuredChallengeDetailScreen> createState() =>
      _StructuredChallengeDetailScreenState();
}

class _StructuredChallengeDetailScreenState
    extends ConsumerState<StructuredChallengeDetailScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final challenge = ref.watch(challengeDetailProvider(widget.challengeId));
    final participants =
        ref.watch(challengeParticipantsProvider(widget.challengeId));
    final me = ref.watch(myChallengeParticipantProvider(widget.challengeId));
    final submissions =
        ref.watch(challengeSubmissionsProvider(widget.challengeId));

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Challenge'),
        actions: [
          IconButton(
            tooltip: 'Call a friend',
            onPressed: _sendCall,
            icon: const Icon(Icons.person_add_alt_1_outlined),
          ),
          IconButton(
            tooltip: 'Challenge calls',
            onPressed: () => context.push('/challenge-calls'),
            icon: const Icon(Icons.call_outlined),
          ),
          IconButton(
            tooltip: 'Share',
            onPressed: _share,
            icon: const Icon(Icons.share_outlined),
          ),
        ],
      ),
      body: challenge.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not load challenge.\n$e')),
        data: (value) => RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 28),
            children: [
              _Cover(challenge: value),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(value.title, style: AppTextStyles.headingMedium),
                    const SizedBox(height: 6),
                    Text('#${value.hashtag}', style: AppTextStyles.link),
                    if (value.description?.isNotEmpty == true) ...[
                      const SizedBox(height: 12),
                      Text(value.description!, style: AppTextStyles.bodyMedium),
                    ],
                    const SizedBox(height: 14),
                    _Countdown(challenge: value),
                    const SizedBox(height: 12),
                    AppButton(
                      label: 'Share challenge',
                      icon: Icons.share_outlined,
                      variant: AppButtonVariant.outline,
                      onPressed: _share,
                    ),
                    if (value.status ==
                        ChallengeDefinitionStatus.completed) ...[
                      const SizedBox(height: 14),
                      _WinnerBanner(
                        participants: participants.valueOrNull,
                        submissions: submissions.valueOrNull,
                        loading:
                            participants.isLoading || submissions.isLoading,
                      ),
                    ],
                    const SizedBox(height: 18),
                    Text('Rules', style: AppTextStyles.titleLarge),
                    const SizedBox(height: 6),
                    Text(
                      value.rulesText?.isNotEmpty == true
                          ? value.rulesText!
                          : 'No extra rules.',
                      style: AppTextStyles.bodyMedium,
                    ),
                    const SizedBox(height: 18),
                    participants.when(
                      loading: () => const LinearProgressIndicator(),
                      error: (_, __) => const SizedBox.shrink(),
                      data: (items) => _Participants(items: items),
                    ),
                    const SizedBox(height: 18),
                    _JoinArea(
                      challenge: value,
                      participant: me.valueOrNull,
                      loading: ref
                          .watch(joinChallengeProvider(widget.challengeId))
                          .loading,
                      onJoin: _join,
                    ),
                    if (value.creatorId == SupabaseService.currentUserId) ...[
                      const SizedBox(height: 14),
                      _CreatorActions(
                        challenge: value,
                        submissions: submissions.valueOrNull,
                        submissionsLoading: submissions.isLoading,
                        submissionsError: submissions.hasError,
                        onOpenVoting: () => _openVoting(value),
                        onComplete: () => _completeChallenge(
                          value,
                          submissions.valueOrNull ?? const [],
                        ),
                      ),
                    ],
                    if (me.valueOrNull != null ||
                        value.creatorId == SupabaseService.currentUserId) ...[
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: AppButton(
                              label: 'Submit proof',
                              icon: Icons.upload_rounded,
                              onPressed: () => context.push(
                                '/challenges/${widget.challengeId}/submit',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: AppButton(
                              label: 'Vote',
                              icon: Icons.how_to_vote_outlined,
                              variant: AppButtonVariant.outline,
                              onPressed: () => context.push(
                                '/challenges/${widget.challengeId}/vote',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Text('Submissions', style: AppTextStyles.titleLarge),
                      const SizedBox(height: 10),
                      submissions.when(
                        loading: () =>
                            const Center(child: CircularProgressIndicator()),
                        error: (e, _) => Text('Could not load proof: $e'),
                        data: (items) => _SubmissionsGrid(
                          items: items,
                          canReview:
                              value.creatorId == SupabaseService.currentUserId,
                          onReview: _review,
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    _LinkedHashtagPosts(
                      hashtagKeyword: value.hashtagKeyword ?? value.hashtag,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _refresh() async {
    ref.invalidate(challengeDetailProvider(widget.challengeId));
    ref.invalidate(challengeParticipantsProvider(widget.challengeId));
    ref.invalidate(myChallengeParticipantProvider(widget.challengeId));
    ref.invalidate(challengeSubmissionsProvider(widget.challengeId));
    ref.invalidate(linkedHashtagPostsProvider);
  }

  Future<void> _share() async {
    final link = Uri(
      scheme: 'challengeapp',
      host: 'challenge',
      queryParameters: {'challenge_id': widget.challengeId},
    ).toString();
    await Clipboard.setData(ClipboardData(text: link));
    if (mounted) Helpers.snack(context, 'Challenge link copied.');
  }

  Future<void> _sendCall() async {
    final username = TextEditingController();
    final message = TextEditingController();
    final send = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Call a friend'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: username,
              decoration: const InputDecoration(hintText: 'Username'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: message,
              maxLines: 3,
              decoration: const InputDecoration(hintText: 'Message (optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Send'),
          ),
        ],
      ),
    );
    final rawUsername = username.text;
    final rawMessage = message.text;
    username.dispose();
    message.dispose();
    if (send != true || !mounted) return;

    try {
      final repository = ref.read(challengesRepositoryProvider);
      final user = await repository.findUserByUsername(rawUsername);
      await repository.sendChallengeCall(
        challengeId: widget.challengeId,
        toUserId: user.id,
        message: rawMessage,
      );
      ref.invalidate(challengeCallsProvider);
      if (mounted) Helpers.snack(context, 'Challenge call sent.');
    } catch (e) {
      if (mounted) Helpers.snack(context, '$e', isError: true);
    }
  }

  Future<void> _join() async {
    final ok = await ref
        .read(joinChallengeProvider(widget.challengeId).notifier)
        .join();
    if (!mounted) return;
    final state = ref.read(joinChallengeProvider(widget.challengeId));
    Helpers.snack(
      context,
      ok ? 'Joined challenge.' : state.error ?? 'Could not join challenge.',
      isError: !ok,
    );
  }

  Future<void> _openVoting(ChallengeDefinitionModel challenge) async {
    try {
      await ref
          .read(challengesRepositoryProvider)
          .openChallengeVoting(challenge.id);
      ref.invalidate(challengeDetailProvider(widget.challengeId));
      ref.invalidate(discoverableChallengesProvider);
      ref.invalidate(trendingChallengesProvider);
      ref.invalidate(unifiedChallengesProvider);
      if (mounted) Helpers.snack(context, 'Voting is now open.');
    } catch (e) {
      if (mounted) Helpers.snack(context, '$e', isError: true);
    }
  }

  Future<void> _completeChallenge(
    ChallengeDefinitionModel challenge,
    List<ChallengeSubmissionModel> submissions,
  ) async {
    final accepted = submissions
        .where((item) => item.status == ChallengeSubmissionStatus.accepted)
        .toList()
      ..sort((a, b) {
        final votes = b.voteCount.compareTo(a.voteCount);
        if (votes != 0) return votes;
        final submitted = a.submittedAt.compareTo(b.submittedAt);
        if (submitted != 0) return submitted;
        return a.id.compareTo(b.id);
      });
    final winner = accepted.isEmpty ? null : accepted.first;
    final tiedTopCount = winner == null
        ? 0
        : accepted.where((item) => item.voteCount == winner.voteCount).length;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          winner == null ? 'Complete challenge?' : 'End voting?',
          style: AppTextStyles.headingSmall,
        ),
        content: Text(
          winner == null
              ? 'There are no accepted submissions. The challenge will be completed without a winner.'
              : 'Winner: @${winner.user?.username ?? 'unknown'} with ${winner.voteCount} votes.'
                  '${tiedTopCount > 1 ? '\n\nTop vote count is tied, so the earliest submitted proof wins.' : ''}',
          style: AppTextStyles.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Complete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      final winnerId =
          await ref.read(challengesRepositoryProvider).completeChallenge(
                challengeId: challenge.id,
                winnerSubmissionId: winner?.id,
              );
      ref.invalidate(challengeDetailProvider(widget.challengeId));
      ref.invalidate(challengeParticipantsProvider(widget.challengeId));
      ref.invalidate(challengeSubmissionsProvider(widget.challengeId));
      ref.invalidate(discoverableChallengesProvider);
      ref.invalidate(trendingChallengesProvider);
      ref.invalidate(unifiedChallengesProvider);
      if (!mounted) return;
      Helpers.snack(
        context,
        winnerId == null
            ? 'Challenge completed without a winner.'
            : 'Challenge completed. Winner selected!',
      );
    } catch (e) {
      if (mounted) Helpers.snack(context, '$e', isError: true);
    }
  }

  Future<void> _review(
    ChallengeSubmissionModel submission,
    ChallengeSubmissionStatus status,
  ) async {
    try {
      await ref
          .read(challengesRepositoryProvider)
          .reviewSubmission(submission.id, status);
      ref.invalidate(challengeSubmissionsProvider(widget.challengeId));
      if (mounted) Helpers.snack(context, 'Submission ${status.name}.');
    } catch (e) {
      if (mounted) Helpers.snack(context, '$e', isError: true);
    }
  }
}

class _WinnerBanner extends StatelessWidget {
  final List<ChallengeParticipantModel>? participants;
  final List<ChallengeSubmissionModel>? submissions;
  final bool loading;

  const _WinnerBanner({
    required this.participants,
    required this.submissions,
    required this.loading,
  });

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const _StatusBox(
        text: 'Loading final result...',
        color: AppColors.success,
      );
    }

    final winnerParticipant = _winnerParticipant(participants ?? const []);
    final winnerSubmission = _winnerSubmission(
      winnerParticipant: winnerParticipant,
      submissions: submissions ?? const [],
    );

    if (winnerParticipant == null && winnerSubmission == null) {
      return const _StatusBox(
        text: 'Challenge completed without a winner',
        color: AppColors.muted,
      );
    }

    final username = winnerParticipant?.user?.username ??
        winnerSubmission?.user?.username ??
        'unknown';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.success, width: 1.4),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _WinnerPreview(submission: winnerSubmission),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Winner',
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.success,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '@$username',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.titleMedium,
                ),
                if (winnerSubmission != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    '${winnerSubmission.voteCount} votes',
                    style: AppTextStyles.bodySmall,
                  ),
                  if (winnerSubmission.caption?.isNotEmpty == true) ...[
                    const SizedBox(height: 4),
                    Text(
                      winnerSubmission.caption!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodySmall,
                    ),
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  ChallengeParticipantModel? _winnerParticipant(
    List<ChallengeParticipantModel> participants,
  ) {
    for (final participant in participants) {
      if (participant.status == ChallengeParticipantStatus.winner) {
        return participant;
      }
    }
    return null;
  }

  ChallengeSubmissionModel? _winnerSubmission({
    required ChallengeParticipantModel? winnerParticipant,
    required List<ChallengeSubmissionModel> submissions,
  }) {
    final accepted = submissions
        .where((item) => item.status == ChallengeSubmissionStatus.accepted)
        .toList()
      ..sort((a, b) {
        final votes = b.voteCount.compareTo(a.voteCount);
        if (votes != 0) return votes;
        final submitted = a.submittedAt.compareTo(b.submittedAt);
        if (submitted != 0) return submitted;
        return a.id.compareTo(b.id);
      });

    if (winnerParticipant != null) {
      for (final submission in accepted) {
        if (submission.userId == winnerParticipant.userId) {
          return submission;
        }
      }
    }

    return accepted.isEmpty ? null : accepted.first;
  }
}

class _WinnerPreview extends StatelessWidget {
  final ChallengeSubmissionModel? submission;

  const _WinnerPreview({required this.submission});

  @override
  Widget build(BuildContext context) {
    final mediaUrl = submission?.mediaUrls.isNotEmpty == true
        ? submission!.mediaUrls.first
        : null;

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 72,
        height: 72,
        child: mediaUrl == null
            ? Container(
                color: AppColors.surfaceVariant,
                alignment: Alignment.center,
                child: const Icon(
                  Icons.workspace_premium_outlined,
                  color: AppColors.success,
                ),
              )
            : _isVideoUrl(mediaUrl)
                ? Container(
                    color: AppColors.surfaceVariant,
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.play_circle_outline_rounded,
                      color: AppColors.muted,
                    ),
                  )
                : Image.network(
                    mediaUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                        Container(color: AppColors.surfaceVariant),
                  ),
      ),
    );
  }
}

class _LinkedHashtagPosts extends ConsumerWidget {
  final String hashtagKeyword;

  const _LinkedHashtagPosts({required this.hashtagKeyword});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(linkedHashtagPostsProvider(hashtagKeyword));

    return async.when(
      loading: () => const LinearProgressIndicator(),
      error: (_, __) => const SizedBox.shrink(),
      data: (posts) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Linked Hashtag Posts',
                    style: AppTextStyles.titleLarge,
                  ),
                ),
                TextButton(
                  onPressed: () =>
                      context.push('/explore/challenge/$hashtagKeyword'),
                  child: Text('See all', style: AppTextStyles.link),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (posts.isEmpty)
              Text(
                'No posts linked to #$hashtagKeyword yet.',
                style: AppTextStyles.bodySmall,
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: posts.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 4,
                  mainAxisSpacing: 4,
                ),
                itemBuilder: (_, index) => _LinkedPostTile(post: posts[index]),
              ),
          ],
        );
      },
    );
  }
}

class _LinkedPostTile extends StatelessWidget {
  final PostModel post;

  const _LinkedPostTile({required this.post});

  @override
  Widget build(BuildContext context) {
    final mediaUrl = post.mediaUrls.isNotEmpty ? post.mediaUrls.first : null;

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (mediaUrl == null)
            Container(
              color: AppColors.surfaceVariant,
              padding: const EdgeInsets.all(8),
              alignment: Alignment.center,
              child: Text(
                post.caption ?? '#${post.challengeKeyword ?? 'challenge'}',
                maxLines: 5,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption,
              ),
            )
          else if (_isVideoUrl(mediaUrl))
            Container(
              color: AppColors.surfaceVariant,
              alignment: Alignment.center,
              child: const Icon(
                Icons.play_circle_outline_rounded,
                color: AppColors.muted,
              ),
            )
          else
            Image.network(
              mediaUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) =>
                  Container(color: AppColors.surfaceVariant),
            ),
          Align(
            alignment: Alignment.bottomLeft,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.56),
                    Colors.transparent,
                  ],
                ),
              ),
              child: Text(
                '@${post.author?.username ?? 'unknown'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption.copyWith(color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  final ChallengeDefinitionModel challenge;

  const _Cover({required this.challenge});

  @override
  Widget build(BuildContext context) {
    final cover = challenge.coverUrl;
    return SizedBox(
      height: 220,
      child: cover == null
          ? Container(
              decoration:
                  const BoxDecoration(gradient: AppColors.primaryGradient),
              child: const Center(
                child: Icon(Icons.emoji_events_outlined,
                    size: 76, color: Colors.white),
              ),
            )
          : Image.network(
              cover,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) =>
                  Container(color: AppColors.surfaceVariant),
            ),
    );
  }
}

class _Countdown extends StatelessWidget {
  final ChallengeDefinitionModel challenge;

  const _Countdown({required this.challenge});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    if (challenge.status == ChallengeDefinitionStatus.completed) {
      return const _StatusBox(
        text: 'Challenge completed',
        color: AppColors.success,
      );
    }
    if (challenge.status == ChallengeDefinitionStatus.voting) {
      return const _StatusBox(
        text: 'Voting is open',
        color: AppColors.secondary,
      );
    }
    if (challenge.status == ChallengeDefinitionStatus.stopped) {
      return const _StatusBox(
        text: 'Challenge stopped',
        color: AppColors.error,
      );
    }

    final target = now.isBefore(challenge.startsAt)
        ? challenge.startsAt
        : challenge.endsAt;
    final remaining = target.difference(now);
    final ended = remaining.isNegative;
    final prefix = now.isBefore(challenge.startsAt) ? 'Starts in' : 'Ends in';
    final text = ended
        ? 'Submission window ended'
        : '$prefix ${remaining.inDays}d '
            '${remaining.inHours.remainder(24)}h '
            '${remaining.inMinutes.remainder(60)}m '
            '${remaining.inSeconds.remainder(60)}s';
    return _StatusBox(
      text: text,
      color: ended ? AppColors.muted : AppColors.primary,
    );
  }
}

class _StatusBox extends StatelessWidget {
  final String text;
  final Color color;

  const _StatusBox({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: AppTextStyles.titleMedium)),
        ],
      ),
    );
  }
}

class _Participants extends StatelessWidget {
  final List<ChallengeParticipantModel> items;

  const _Participants({required this.items});

  @override
  Widget build(BuildContext context) {
    final visible = items.take(8).toList();
    final winners =
        items.where((item) => item.status == ChallengeParticipantStatus.winner);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${items.length} participants', style: AppTextStyles.titleLarge),
        const SizedBox(height: 10),
        Row(
          children: [
            ...visible.map(
              (item) => Padding(
                padding: const EdgeInsets.only(right: 6),
                child: AvatarWidget(
                  avatarUrl: item.user?.avatarUrl,
                  fallbackText: item.user?.username,
                  size: 34,
                  showRing: true,
                ),
              ),
            ),
            if (items.length > 8)
              Text('+${items.length - 8}', style: AppTextStyles.bodyMedium),
          ],
        ),
        for (final winner in winners) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.success),
            ),
            child: Row(
              children: [
                AvatarWidget(
                  avatarUrl: winner.user?.avatarUrl,
                  fallbackText: winner.user?.username,
                  size: 34,
                  showRing: true,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Winner: @${winner.user?.username ?? 'unknown'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.titleMedium.copyWith(
                      color: AppColors.success,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _JoinArea extends StatelessWidget {
  final ChallengeDefinitionModel challenge;
  final ChallengeParticipantModel? participant;
  final bool loading;
  final VoidCallback onJoin;

  const _JoinArea({
    required this.challenge,
    required this.participant,
    required this.loading,
    required this.onJoin,
  });

  @override
  Widget build(BuildContext context) {
    if (participant != null) {
      return Text(
        'You joined this challenge.',
        style: AppTextStyles.bodyMedium.copyWith(color: AppColors.success),
      );
    }
    final isCreator = challenge.creatorId == SupabaseService.currentUserId;
    return AppButton(
      label: isCreator ? 'Challenge launched' : 'Join challenge',
      loading: loading,
      onPressed: !isCreator && challenge.isJoinable ? onJoin : null,
    );
  }
}

class _CreatorActions extends StatelessWidget {
  final ChallengeDefinitionModel challenge;
  final List<ChallengeSubmissionModel>? submissions;
  final bool submissionsLoading;
  final bool submissionsError;
  final VoidCallback onOpenVoting;
  final VoidCallback onComplete;

  const _CreatorActions({
    required this.challenge,
    required this.submissions,
    required this.submissionsLoading,
    required this.submissionsError,
    required this.onOpenVoting,
    required this.onComplete,
  });

  @override
  Widget build(BuildContext context) {
    if (challenge.status == ChallengeDefinitionStatus.voting) {
      final acceptedCount = (submissions ?? const [])
          .where((item) => item.status == ChallengeSubmissionStatus.accepted)
          .length;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            submissionsError
                ? 'Could not load submissions. Refresh before completing.'
                : '$acceptedCount accepted submissions ready for results.',
            style: AppTextStyles.bodySmall,
          ),
          const SizedBox(height: 8),
          AppButton(
            label: 'Complete challenge',
            icon: Icons.workspace_premium_outlined,
            loading: submissionsLoading,
            variant: AppButtonVariant.outline,
            onPressed:
                submissionsLoading || submissionsError ? null : onComplete,
          ),
        ],
      );
    }

    if (challenge.status != ChallengeDefinitionStatus.active) {
      return Text(
        'Status: ${challenge.status.name}',
        style: AppTextStyles.bodyMedium,
      );
    }
    final votingReady = !DateTime.now().isBefore(challenge.endsAt);
    if (!votingReady) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Voting opens after the submission window ends.',
            style: AppTextStyles.bodySmall,
          ),
          const SizedBox(height: 8),
          const AppButton(
            label: 'Open voting',
            icon: Icons.how_to_vote_outlined,
            variant: AppButtonVariant.outline,
            onPressed: null,
          ),
        ],
      );
    }
    return AppButton(
      label: 'Open voting',
      icon: Icons.how_to_vote_outlined,
      variant: AppButtonVariant.outline,
      onPressed: onOpenVoting,
    );
  }
}

class _SubmissionsGrid extends StatelessWidget {
  final List<ChallengeSubmissionModel> items;
  final bool canReview;
  final void Function(
    ChallengeSubmissionModel submission,
    ChallengeSubmissionStatus status,
  ) onReview;

  const _SubmissionsGrid({
    required this.items,
    required this.canReview,
    required this.onReview,
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Text('No submissions yet.', style: AppTextStyles.bodySmall);
    }
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 4,
        mainAxisSpacing: 4,
      ),
      itemBuilder: (_, index) {
        final item = items[index];
        Widget preview;
        if (item.mediaUrls.isEmpty) {
          preview = Container(
            padding: const EdgeInsets.all(8),
            color: AppColors.surfaceVariant,
            child: Text(
              item.caption ?? 'Text proof',
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption,
            ),
          );
        } else {
          preview = _isVideoUrl(item.mediaUrls.first)
              ? Container(
                  color: AppColors.surfaceVariant,
                  child: const Icon(Icons.play_circle_outline_rounded),
                )
              : Image.network(
                  item.mediaUrls.first,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) =>
                      Container(color: AppColors.surfaceVariant),
                );
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            preview,
            if (canReview && item.status == ChallengeSubmissionStatus.pending)
              Align(
                alignment: Alignment.bottomCenter,
                child: Container(
                  color: Colors.black54,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () =>
                            onReview(item, ChallengeSubmissionStatus.accepted),
                        icon: const Icon(Icons.check,
                            size: 18, color: AppColors.success),
                      ),
                      IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () =>
                            onReview(item, ChallengeSubmissionStatus.rejected),
                        icon: const Icon(Icons.close,
                            size: 18, color: AppColors.error),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

bool _isVideoUrl(String url) {
  final path = Uri.tryParse(url)?.path.toLowerCase() ?? url.toLowerCase();
  return path.endsWith('.mp4') ||
      path.endsWith('.mov') ||
      path.endsWith('.m4v') ||
      path.endsWith('.webm');
}
