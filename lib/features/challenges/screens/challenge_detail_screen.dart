import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_text_styles.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../core/utils/helpers.dart';
import '../../../shared/models/post_model.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/avatar_widget.dart';
import '../data/challenge_models.dart';
import '../providers/challenges_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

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
            icon: const Icon(AppIcons.person_add_alt_1_outlined),
          ),
          IconButton(
            tooltip: 'Challenge calls',
            onPressed: () => context.push('/challenge-calls'),
            icon: const Icon(AppIcons.call_outlined),
          ),
          IconButton(
            tooltip: 'Share',
            onPressed: _share,
            icon: const Icon(AppIcons.share_outlined),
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
                    _ChallengeStatusHeader(
                      challenge: value,
                      winnerSubmission: _winnerSubmissionFor(
                        value,
                        submissions.valueOrNull ?? const [],
                      ),
                    ),
                    const SizedBox(height: 12),
                    AppButton(
                      label: 'Share challenge',
                      icon: AppIcons.share_outlined,
                      variant: AppButtonVariant.outline,
                      onPressed: _share,
                    ),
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
                    _MySubmissionRankCard(
                      challenge: value,
                      submissions: submissions.valueOrNull ?? const [],
                    ),
                    if (value.creatorId == SupabaseService.currentUserId) ...[
                      const SizedBox(height: 14),
                      _CreatorActions(
                        challenge: value,
                        submissions: submissions.valueOrNull,
                        submissionsLoading: submissions.isLoading,
                        submissionsError: submissions.hasError,
                        onOpenVoting: () => _openVoting(value),
                        onPickWinner: () => _pickWinner(
                          value,
                          submissions.valueOrNull ?? const [],
                        ),
                      ),
                    ],
                    if (value.status ==
                        ChallengeDefinitionStatus.completed) ...[
                      const SizedBox(height: 18),
                      Text('Winner', style: AppTextStyles.titleLarge),
                      const SizedBox(height: 10),
                      _WinnerSection(
                        submission: _winnerSubmissionFor(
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
                              icon: AppIcons.upload_rounded,
                              onPressed: value.isJoinable
                                  ? () => context.push(
                                        '/challenges/${widget.challengeId}/submit',
                                      )
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: AppButton(
                              label: 'Vote',
                              icon: AppIcons.how_to_vote_outlined,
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
                          challenge: value,
                          items: items,
                          canReview: value.creatorId ==
                                  SupabaseService.currentUserId &&
                              value.status == ChallengeDefinitionStatus.active,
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
    ref.invalidate(challengeWinnerAnnouncementsProvider);
  }

  Future<void> _share() async {
    final challenge = ref.read(challengeDetailProvider(widget.challengeId));
    final title = challenge.valueOrNull?.title ?? 'this challenge';
    final link = 'daredrop://challenge/${widget.challengeId}';
    await Clipboard.setData(ClipboardData(text: link));
    await SharePlus.instance.share(
      ShareParams(
        text: 'Join my challenge: $title $link',
        subject: title,
      ),
    );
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
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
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
      ref.invalidate(challengeWinnerAnnouncementsProvider);
      if (mounted) Helpers.snack(context, 'Voting is now open.');
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (mounted) Helpers.snack(context, '$e', isError: true);
    }
  }

  Future<void> _pickWinner(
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
    if (accepted.isEmpty) {
      Helpers.snack(context, 'Accept at least one submission first.',
          isError: true);
      return;
    }

    final selected = await showModalBottomSheet<ChallengeSubmissionModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => PickWinnerBottomSheet(submissions: accepted),
    );
    if (selected == null || !mounted) return;

    final confirmed = await _confirmWinner(selected);
    if (confirmed != true || !mounted) return;

    try {
      await creatorSelectChallengeWinner(
        ref,
        challengeId: challenge.id,
        submissionId: selected.id,
      );
      if (!mounted) return;
      Helpers.snack(context, 'Winner selected.');
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (mounted) Helpers.snack(context, '$e', isError: true);
    }
  }

  Future<bool?> _confirmWinner(ChallengeSubmissionModel winner) {
    return showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Pick this winner?', style: AppTextStyles.headingSmall),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _WinnerPreview(submission: winner, size: 120),
            const SizedBox(height: 12),
            Text(
              '@${winner.user?.username ?? 'unknown'}',
              style: AppTextStyles.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              '${winner.voteCount} votes',
              style: AppTextStyles.bodySmall,
            ),
            if (winner.caption?.isNotEmpty == true) ...[
              const SizedBox(height: 8),
              Text(
                winner.caption!,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.bodyMedium,
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm winner'),
          ),
        ],
      ),
    );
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
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (mounted) Helpers.snack(context, '$e', isError: true);
    }
  }
}

class _ChallengeStatusHeader extends StatelessWidget {
  final ChallengeDefinitionModel challenge;
  final ChallengeSubmissionModel? winnerSubmission;

  const _ChallengeStatusHeader({
    required this.challenge,
    required this.winnerSubmission,
  });

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    if (challenge.status == ChallengeDefinitionStatus.completed) {
      final username = winnerSubmission?.user?.username;
      return _StatusPanel(
        color: AppColors.accentGold,
        icon: AppIcons.workspace_premium_rounded,
        title: 'COMPLETED',
        body: username == null ? 'Challenge completed' : 'Winner: @$username',
        avatar: winnerSubmission?.user == null
            ? null
            : AvatarWidget(
                avatarUrl: winnerSubmission!.user?.avatarUrl,
                fallbackText: winnerSubmission!.user?.username,
                size: 34,
                showRing: true,
              ),
      );
    }
    if (challenge.status == ChallengeDefinitionStatus.voting) {
      final closesAt = challenge.endsAt.add(const Duration(hours: 24));
      final remaining = closesAt.difference(now);
      return _StatusPanel(
        color: AppColors.accentAmber,
        icon: AppIcons.how_to_vote_outlined,
        title: 'VOTING',
        body: remaining.isNegative
            ? 'Voting is closing soon'
            : 'Voting closes in ${_formatDuration(remaining)}',
      );
    }
    if (challenge.status == ChallengeDefinitionStatus.stopped) {
      return const _StatusPanel(
        color: AppColors.error,
        icon: AppIcons.stop_circle_outlined,
        title: 'STOPPED',
        body: 'Challenge stopped',
      );
    }

    final target = now.isBefore(challenge.startsAt)
        ? challenge.startsAt
        : challenge.endsAt;
    final remaining = target.difference(now);
    final active = challenge.status == ChallengeDefinitionStatus.active &&
        now.isAfter(challenge.startsAt) &&
        now.isBefore(challenge.endsAt);
    return _StatusPanel(
      color: active ? AppColors.success : AppColors.primary,
      icon: active ? AppIcons.play_circle_outline : AppIcons.schedule_rounded,
      title: active ? 'ACTIVE' : challenge.status.name.toUpperCase(),
      body: remaining.isNegative
          ? 'Submission window ended'
          : '${now.isBefore(challenge.startsAt) ? 'Starts' : 'Ends'} in ${_formatDuration(remaining)}',
    );
  }
}

class _StatusPanel extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String title;
  final String body;
  final Widget? avatar;

  const _StatusPanel({
    required this.color,
    required this.icon,
    required this.title,
    required this.body,
    this.avatar,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color, width: 1.2),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTextStyles.caption.copyWith(
                    color: color,
                  ),
                ),
                const SizedBox(height: 2),
                Text(body, style: AppTextStyles.titleMedium),
              ],
            ),
          ),
          if (avatar != null) ...[
            const SizedBox(width: 10),
            avatar!,
          ],
        ],
      ),
    );
  }
}

class _WinnerSection extends StatelessWidget {
  final ChallengeSubmissionModel? submission;

  const _WinnerSection({required this.submission});

  @override
  Widget build(BuildContext context) {
    final item = submission;
    if (item == null) {
      return const _StatusBox(
        text: 'Challenge completed without a winner',
        color: AppColors.muted,
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.accentGold, width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.accentGold.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Winner',
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.accentGold,
                  ),
                ),
              ),
              const Spacer(),
              Text('${item.voteCount} votes', style: AppTextStyles.bodySmall),
            ],
          ),
          const SizedBox(height: 12),
          _WinnerPreview(submission: item, size: 210),
          const SizedBox(height: 12),
          Row(
            children: [
              AvatarWidget(
                avatarUrl: item.user?.avatarUrl,
                fallbackText: item.user?.username,
                size: 38,
                showRing: true,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '@${item.user?.username ?? 'unknown'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.titleMedium,
                ),
              ),
            ],
          ),
          if (item.caption?.isNotEmpty == true) ...[
            const SizedBox(height: 8),
            Text(
              item.caption!,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodyMedium,
            ),
          ],
        ],
      ),
    );
  }
}

class _MySubmissionRankCard extends StatelessWidget {
  final ChallengeDefinitionModel challenge;
  final List<ChallengeSubmissionModel> submissions;

  const _MySubmissionRankCard({
    required this.challenge,
    required this.submissions,
  });

  @override
  Widget build(BuildContext context) {
    if (challenge.status != ChallengeDefinitionStatus.voting &&
        challenge.status != ChallengeDefinitionStatus.completed) {
      return const SizedBox.shrink();
    }
    final uid = SupabaseService.currentUserId;
    if (uid == null) return const SizedBox.shrink();
    final mine = submissions.where((item) => item.userId == uid).firstOrNull;
    if (mine == null || mine.status != ChallengeSubmissionStatus.accepted) {
      return const SizedBox.shrink();
    }
    final rank = mine.finalRank ?? _rankFor(mine, submissions);
    if (rank == null) return const SizedBox.shrink();
    final label = challenge.status == ChallengeDefinitionStatus.completed
        ? 'Your final rank'
        : 'Your current rank';
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            const Icon(AppIcons.leaderboard_outlined, color: AppColors.primary),
            const SizedBox(width: 10),
            Expanded(child: Text(label, style: AppTextStyles.titleMedium)),
            Text('#$rank', style: AppTextStyles.headingSmall),
          ],
        ),
      ),
    );
  }
}

class PickWinnerBottomSheet extends StatelessWidget {
  final List<ChallengeSubmissionModel> submissions;

  const PickWinnerBottomSheet({super.key, required this.submissions});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text('Pick Winner', style: AppTextStyles.headingSmall),
            const SizedBox(height: 10),
            SizedBox(
              height: MediaQuery.of(context).size.height * 0.58,
              child: ListView.separated(
                itemCount: submissions.length,
                separatorBuilder: (_, __) =>
                    const Divider(color: AppColors.divider),
                itemBuilder: (_, index) {
                  final item = submissions[index];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: _SubmissionThumb(submission: item),
                    title: Text(
                      '@${item.user?.username ?? 'unknown'}',
                      style: AppTextStyles.titleMedium,
                    ),
                    subtitle: Text(
                      '${item.voteCount} votes'
                      '${item.caption?.isNotEmpty == true ? ' - ${item.caption}' : ''}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodySmall,
                    ),
                    trailing:
                        Text('#${index + 1}', style: AppTextStyles.titleMedium),
                    onTap: () => Navigator.pop(context, item),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SubmissionThumb extends StatelessWidget {
  final ChallengeSubmissionModel submission;

  const _SubmissionThumb({required this.submission});

  @override
  Widget build(BuildContext context) {
    return _WinnerPreview(submission: submission, size: 52);
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    return iterator.moveNext() ? iterator.current : null;
  }
}

ChallengeSubmissionModel? _winnerSubmissionFor(
  ChallengeDefinitionModel challenge,
  List<ChallengeSubmissionModel> submissions,
) {
  if (challenge.winnerSubmission != null) return challenge.winnerSubmission;
  final id = challenge.winnerSubmissionId;
  if (id == null) return null;
  return submissions.where((item) => item.id == id).firstOrNull;
}

int? _rankFor(
  ChallengeSubmissionModel target,
  List<ChallengeSubmissionModel> submissions,
) {
  final ranked = submissions
      .where((item) => item.status == ChallengeSubmissionStatus.accepted)
      .toList()
    ..sort((a, b) {
      final votes = b.voteCount.compareTo(a.voteCount);
      if (votes != 0) return votes;
      final submitted = a.submittedAt.compareTo(b.submittedAt);
      if (submitted != 0) return submitted;
      return a.id.compareTo(b.id);
    });
  final index = ranked.indexWhere((item) => item.id == target.id);
  return index == -1 ? null : index + 1;
}

String _formatDuration(Duration duration) {
  final safe = duration.isNegative ? Duration.zero : duration;
  final days = safe.inDays;
  final hours = safe.inHours.remainder(24);
  final minutes = safe.inMinutes.remainder(60);
  if (days > 0) return '${days}d ${hours}h';
  if (hours > 0) return '${hours}h ${minutes}m';
  return '${minutes}m';
}

class _WinnerPreview extends StatelessWidget {
  final ChallengeSubmissionModel? submission;
  final double size;

  const _WinnerPreview({required this.submission, this.size = 72});

  @override
  Widget build(BuildContext context) {
    final mediaUrl = submission?.mediaUrls.isNotEmpty == true
        ? submission!.mediaUrls.first
        : null;

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: size,
        height: size,
        child: mediaUrl == null
            ? Container(
                color: AppColors.surfaceVariant,
                alignment: Alignment.center,
                child: const Icon(
                  AppIcons.workspace_premium_outlined,
                  color: AppColors.success,
                ),
              )
            : _isVideoUrl(mediaUrl)
                ? Container(
                    color: AppColors.surfaceVariant,
                    alignment: Alignment.center,
                    child: const Icon(
                      AppIcons.play_circle_outline_rounded,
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
                AppIcons.play_circle_outline_rounded,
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
                    AppColors.black.withValues(alpha: 0.56),
                    AppColors.transparent,
                  ],
                ),
              ),
              child: Text(
                '@${post.author?.username ?? 'unknown'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption.copyWith(color: AppColors.white),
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
                child: Icon(AppIcons.emoji_events_outlined,
                    size: 76, color: AppColors.white),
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
  final VoidCallback onPickWinner;

  const _CreatorActions({
    required this.challenge,
    required this.submissions,
    required this.submissionsLoading,
    required this.submissionsError,
    required this.onOpenVoting,
    required this.onPickWinner,
  });

  @override
  Widget build(BuildContext context) {
    if (challenge.status == ChallengeDefinitionStatus.voting) {
      final accepted = (submissions ?? const [])
          .where((item) => item.status == ChallengeSubmissionStatus.accepted)
          .toList()
        ..sort((a, b) {
          final votes = b.voteCount.compareTo(a.voteCount);
          if (votes != 0) return votes;
          final submitted = a.submittedAt.compareTo(b.submittedAt);
          if (submitted != 0) return submitted;
          return a.id.compareTo(b.id);
        });
      final leader = accepted.isEmpty ? null : accepted.first;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            submissionsError
                ? 'Could not load submissions. Refresh before completing.'
                : leader == null
                    ? 'No accepted submissions are ready for voting.'
                    : 'Leading: @${leader.user?.username ?? 'unknown'} with ${leader.voteCount} votes.',
            style: AppTextStyles.bodySmall,
          ),
          const SizedBox(height: 8),
          AppButton(
            label: 'Pick Winner Now',
            icon: AppIcons.workspace_premium_outlined,
            loading: submissionsLoading,
            variant: AppButtonVariant.outline,
            onPressed:
                submissionsLoading || submissionsError || accepted.isEmpty
                    ? null
                    : onPickWinner,
          ),
        ],
      );
    }

    if (challenge.status == ChallengeDefinitionStatus.completed) {
      return Text(
        'Winner has been declared.',
        style: AppTextStyles.bodyMedium.copyWith(color: AppColors.success),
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
      final pendingCount = (submissions ?? const [])
          .where((item) => item.status == ChallengeSubmissionStatus.pending)
          .length;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            pendingCount == 0
                ? 'Review pending submissions here. Voting opens after the submission window ends.'
                : '$pendingCount pending submissions need review. Voting opens after the submission window ends.',
            style: AppTextStyles.bodySmall,
          ),
          const SizedBox(height: 8),
          const AppButton(
            label: 'Open voting',
            icon: AppIcons.how_to_vote_outlined,
            variant: AppButtonVariant.outline,
            onPressed: null,
          ),
        ],
      );
    }
    return AppButton(
      label: 'Open voting',
      icon: AppIcons.how_to_vote_outlined,
      variant: AppButtonVariant.outline,
      onPressed: onOpenVoting,
    );
  }
}

class _SubmissionsGrid extends StatelessWidget {
  final ChallengeDefinitionModel challenge;
  final List<ChallengeSubmissionModel> items;
  final bool canReview;
  final void Function(
    ChallengeSubmissionModel submission,
    ChallengeSubmissionStatus status,
  ) onReview;

  const _SubmissionsGrid({
    required this.challenge,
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
                  child: const Icon(AppIcons.play_circle_outline_rounded),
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
            Positioned(
              top: 6,
              left: 6,
              child: _SubmissionBadge(
                text: _submissionBadgeText(item),
                highlighted: challenge.winnerSubmissionId == item.id,
              ),
            ),
            if (canReview && item.status == ChallengeSubmissionStatus.pending)
              Align(
                alignment: Alignment.bottomCenter,
                child: Container(
                  color: AppColors.black54,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () =>
                            onReview(item, ChallengeSubmissionStatus.accepted),
                        icon: const Icon(AppIcons.check,
                            size: 18, color: AppColors.success),
                      ),
                      IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () =>
                            onReview(item, ChallengeSubmissionStatus.rejected),
                        icon: const Icon(AppIcons.close,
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

  String _submissionBadgeText(ChallengeSubmissionModel item) {
    if (challenge.winnerSubmissionId == item.id) return 'Winner';
    if (challenge.status == ChallengeDefinitionStatus.completed &&
        item.finalRank != null) {
      return '#${item.finalRank}';
    }
    if (challenge.status == ChallengeDefinitionStatus.voting &&
        item.status == ChallengeSubmissionStatus.accepted) {
      return '${item.voteCount} votes';
    }
    return item.status.name;
  }
}

class _SubmissionBadge extends StatelessWidget {
  final String text;
  final bool highlighted;

  const _SubmissionBadge({
    required this.text,
    required this.highlighted,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: highlighted
            ? AppColors.accentGold
            : AppColors.black.withValues(alpha: 0.58),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: AppTextStyles.caption.copyWith(
          color: highlighted ? AppColors.black : AppColors.white,
        ),
      ),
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
