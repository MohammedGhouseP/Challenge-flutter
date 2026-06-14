import 'package:challenge_app/core/notifications/notification_router.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test("notification type 'like' routes to correct post screen", () {
    expect(
      routeForNotificationFields(type: 'like', postId: 'post-1'),
      '/notifications?post_id=post-1',
    );
  });

  test("notification type 'comment' routes to post screen", () {
    expect(
      routeForNotificationFields(type: 'comment', postId: 'post-1'),
      '/notifications?post_id=post-1',
    );
  });

  test("notification type 'follow' routes to profile screen", () {
    expect(
      routeForNotificationFields(type: 'follow', senderId: 'user-1'),
      '/profile/user-1',
    );
  });

  test("notification type 'challenge_call' routes to calls screen", () {
    expect(
      routeForNotificationFields(type: 'challenge_call'),
      '/challenge-calls',
    );
  });

  test("notification type 'challenge_winner' routes to challenge", () {
    expect(
      routeForNotificationFields(
        type: 'challenge_winner',
        challengeId: 'challenge-1',
      ),
      '/challenges/challenge-1',
    );
  });

  test('unknown notification type routes to /notifications', () {
    expect(
      routeForNotificationFields(type: 'nope'),
      '/notifications',
    );
  });
}
