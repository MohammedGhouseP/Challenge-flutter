import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/stories_repository.dart';
import '../data/story_models.dart';

final storiesRepositoryProvider = Provider<StoriesRepository>((ref) {
  return StoriesRepository();
});

final storyGroupsProvider = StreamProvider<List<StoryGroup>>((ref) {
  return ref.watch(storiesRepositoryProvider).watchStoryGroups();
});

final storyViewersProvider =
    FutureProvider.family<List<StoryViewerModel>, String>((ref, storyId) {
  return ref.watch(storiesRepositoryProvider).fetchViewers(storyId);
});
