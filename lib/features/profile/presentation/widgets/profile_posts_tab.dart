import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../shared/models/post_model.dart';
import '../../../explore/presentation/screens/post_modal_viewer.dart';
import '../../../explore/presentation/widgets/post_grid_tile.dart';
import '../providers/profile_provider.dart';
import 'package:challenge_app/core/theme/app_icons.dart';

class ProfilePostsTab extends ConsumerWidget {
  final String userId;
  final PostType type;
  const ProfilePostsTab({
    super.key,
    required this.userId,
    required this.type,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(userPostsProvider((userId: userId, type: type)));
    return async.when(
      loading: () => const Center(
        child: CircularProgressIndicator(
          valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
        ),
      ),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(e.toString(), style: AppTextStyles.bodyMedium),
        ),
      ),
      data: (posts) {
        if (posts.isEmpty) {
          return _Empty(type: type);
        }
        return GridView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 1),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 2,
            mainAxisSpacing: 2,
            childAspectRatio: 1,
          ),
          itemCount: posts.length,
          itemBuilder: (_, i) => PostGridTile(
            post: posts[i],
            onTap: () => PostModalViewer.open(context, posts[i]),
          ),
        );
      },
    );
  }
}

class _Empty extends StatelessWidget {
  final PostType type;
  const _Empty({required this.type});

  @override
  Widget build(BuildContext context) {
    final isChallenge = type == PostType.challenge;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isChallenge
                  ? AppIcons.emoji_events_outlined
                  : AppIcons.photo_camera_outlined,
              color: AppColors.muted,
              size: 64,
            ),
            const SizedBox(height: 12),
            Text(
              isChallenge ? 'No challenges yet' : 'No posts yet',
              style: AppTextStyles.bodyLarge,
            ),
          ],
        ),
      ),
    );
  }
}
