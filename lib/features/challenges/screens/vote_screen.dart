import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_text_styles.dart';
import '../../../core/utils/helpers.dart';
import '../../../shared/widgets/app_button.dart';
import '../../home/presentation/widgets/post_video_player.dart';
import '../data/challenge_models.dart';
import '../providers/challenges_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class VoteScreen extends ConsumerWidget {
  final String challengeId;

  const VoteScreen({super.key, required this.challengeId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final challenge = ref.watch(challengeDetailProvider(challengeId));
    final submissions = ref.watch(challengeSubmissionsProvider(challengeId));
    final votes = ref.watch(challengeVotesProvider(challengeId));
    final votingOpen =
        challenge.valueOrNull?.status == ChallengeDefinitionStatus.voting;
    final votesLoaded = votes.hasValue;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Vote')),
      body: submissions.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (all) {
          final items = all
              .where(
                  (item) => item.status == ChallengeSubmissionStatus.accepted)
              .toList();
          if (items.isEmpty) {
            return const Center(child: Text('No accepted submissions yet.'));
          }
          return PageView.builder(
            itemCount: items.length,
            itemBuilder: (_, index) {
              final item = items[index];
              final alreadyVoted =
                  votes.valueOrNull?.contains(item.id) ?? false;
              return _SubmissionCard(
                submission: item,
                voteState: _VoteButtonState.from(
                  votingOpen: votingOpen,
                  votesLoaded: votesLoaded,
                  alreadyVoted: alreadyVoted,
                  challengeLoaded: challenge.hasValue,
                ),
                onVote: votingOpen && votesLoaded && !alreadyVoted
                    ? () => _vote(context, ref, item.id)
                    : null,
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _vote(
    BuildContext context,
    WidgetRef ref,
    String submissionId,
  ) async {
    try {
      await ref
          .read(challengesRepositoryProvider)
          .voteForSubmission(submissionId);
      ref.invalidate(challengeSubmissionsProvider(challengeId));
      ref.invalidate(challengeVotesProvider(challengeId));
      if (context.mounted) Helpers.snack(context, 'Vote recorded.');
    } catch (e, stackTrace) {
      Helpers.reportError(e, stackTrace);
      if (context.mounted) Helpers.snack(context, '$e', isError: true);
    }
  }
}

class _SubmissionCard extends StatelessWidget {
  final ChallengeSubmissionModel submission;
  final _VoteButtonState voteState;
  final VoidCallback? onVote;

  const _SubmissionCard({
    required this.submission,
    required this.voteState,
    required this.onVote,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: submission.mediaUrls.isEmpty
                  ? Container(
                      color: AppColors.surface,
                      padding: const EdgeInsets.all(22),
                      alignment: Alignment.center,
                      child: Text(
                        submission.caption ?? 'Text proof',
                        style: AppTextStyles.headingSmall,
                      ),
                    )
                  : _isVideoUrl(submission.mediaUrls.first)
                      ? PostVideoPlayer(url: submission.mediaUrls.first)
                      : Image.network(
                          submission.mediaUrls.first,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              Container(color: AppColors.surfaceVariant),
                        ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '@${submission.user?.username ?? 'unknown'}',
            style: AppTextStyles.titleMedium,
          ),
          if (submission.caption?.isNotEmpty == true) ...[
            const SizedBox(height: 6),
            Text(
              submission.caption!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodyMedium,
            ),
          ],
          const SizedBox(height: 8),
          Text('${submission.voteCount} votes', style: AppTextStyles.bodySmall),
          const SizedBox(height: 12),
          AppButton(
            label: voteState.label,
            icon: AppIcons.how_to_vote_outlined,
            onPressed: onVote,
          ),
        ],
      ),
    );
  }
}

class _VoteButtonState {
  final String label;

  const _VoteButtonState(this.label);

  factory _VoteButtonState.from({
    required bool votingOpen,
    required bool votesLoaded,
    required bool alreadyVoted,
    required bool challengeLoaded,
  }) {
    if (!challengeLoaded) return const _VoteButtonState('Loading challenge');
    if (!votingOpen) return const _VoteButtonState('Voting closed');
    if (!votesLoaded) return const _VoteButtonState('Loading votes');
    if (alreadyVoted) return const _VoteButtonState('Already voted');
    return const _VoteButtonState('Vote');
  }
}

bool _isVideoUrl(String url) {
  final path = Uri.tryParse(url)?.path.toLowerCase() ?? url.toLowerCase();
  return path.endsWith('.mp4') ||
      path.endsWith('.mov') ||
      path.endsWith('.m4v') ||
      path.endsWith('.webm');
}
