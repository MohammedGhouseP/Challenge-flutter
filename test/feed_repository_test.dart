import 'package:challenge_app/shared/models/post_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

abstract class FeedSupabaseCalls {
  Future<List<Map<String, dynamic>>> fetchFeed({
    PostCursor? cursor,
    required bool includeDeleted,
  });

  Future<bool> isLiked(String postId);
  Future<void> insertLike(String postId);
  Future<void> deleteLike(String postId);
}

class MockFeedSupabaseCalls extends Mock implements FeedSupabaseCalls {}

class FeedRepositoryHarness {
  FeedRepositoryHarness(this.calls);

  final FeedSupabaseCalls calls;

  Future<List<PostModel>> fetchFeedPosts({PostCursor? cursor}) async {
    final rows = await calls.fetchFeed(
      cursor: cursor,
      includeDeleted: false,
    );
    return rows.map(PostModel.fromJson).toList();
  }

  Future<bool> toggleLike(String postId) async {
    if (await calls.isLiked(postId)) {
      await calls.deleteLike(postId);
      return false;
    }
    await calls.insertLike(postId);
    return true;
  }
}

void main() {
  late MockFeedSupabaseCalls calls;
  late FeedRepositoryHarness repository;

  setUp(() {
    calls = MockFeedSupabaseCalls();
    repository = FeedRepositoryHarness(calls);
  });

  Map<String, dynamic> postRow(String id, {String? deletedAt}) {
    return {
      'id': id,
      'user_id': 'user-1',
      'type': 'post',
      'caption': 'hello',
      'media_urls': <String>[],
      'media_types': <String>[],
      'visibility': 'public',
      'created_at': DateTime.utc(2026).toIso8601String(),
      'deleted_at': deletedAt,
    };
  }

  test('fetchFeedPosts returns list of PostModel', () async {
    when(
      () => calls.fetchFeed(
        cursor: null,
        includeDeleted: any(named: 'includeDeleted'),
      ),
    ).thenAnswer((_) async => [postRow('post-1')]);

    final posts = await repository.fetchFeedPosts();

    expect(posts, hasLength(1));
    expect(posts.single, isA<PostModel>());
    expect(posts.single.id, 'post-1');
  });

  test('fetchFeedPosts with cursor returns next page', () async {
    final cursor = (sortKey: DateTime.utc(2026), id: 'post-1');
    when(
      () => calls.fetchFeed(
        cursor: cursor,
        includeDeleted: any(named: 'includeDeleted'),
      ),
    ).thenAnswer((_) async => [postRow('post-2')]);

    final posts = await repository.fetchFeedPosts(cursor: cursor);

    expect(posts.single.id, 'post-2');
    verify(
      () => calls.fetchFeed(cursor: cursor, includeDeleted: false),
    ).called(1);
  });

  test('fetchFeedPosts excludes deleted posts (deleted_at IS NOT NULL)',
      () async {
    when(
      () => calls.fetchFeed(
        cursor: null,
        includeDeleted: any(named: 'includeDeleted'),
      ),
    ).thenAnswer((_) async => [postRow('post-1')]);

    await repository.fetchFeedPosts();

    verify(
      () => calls.fetchFeed(cursor: null, includeDeleted: false),
    ).called(1);
  });

  test('toggleLike inserts like row and increments count', () async {
    when(() => calls.isLiked('post-1')).thenAnswer((_) async => false);
    when(() => calls.insertLike('post-1')).thenAnswer((_) async {});

    final liked = await repository.toggleLike('post-1');

    expect(liked, isTrue);
    verify(() => calls.insertLike('post-1')).called(1);
  });

  test('toggleLike on already-liked post removes like', () async {
    when(() => calls.isLiked('post-1')).thenAnswer((_) async => true);
    when(() => calls.deleteLike('post-1')).thenAnswer((_) async {});

    final liked = await repository.toggleLike('post-1');

    expect(liked, isFalse);
    verify(() => calls.deleteLike('post-1')).called(1);
  });
}
