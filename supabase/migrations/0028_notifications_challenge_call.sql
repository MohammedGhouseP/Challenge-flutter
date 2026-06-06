-- =====================================================================
-- Part 30 - Allow 'challenge_call' notification type
-- =====================================================================
-- Adds challenge_call to the notifications type check so 1v1 challenge
-- calls can create an in-app notification that routes to /challenge-calls.
-- =====================================================================

alter table public.notifications
  drop constraint if exists notifications_type_check;

alter table public.notifications
  add constraint notifications_type_check
  check (
    type in (
      'like',
      'comment',
      'comment_reply',
      'follow',
      'challenge',
      'challenge_call',
      'share',
      'challenge_winner',
      'challenge_voting_started',
      'challenge_ending_soon',
      'post_tag'
    )
  );
