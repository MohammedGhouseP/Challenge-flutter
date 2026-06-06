-- =====================================================================
-- Part 29 - Performance: covering indexes for FKs + drop duplicate index
-- =====================================================================
-- Adds covering indexes for every unindexed foreign key flagged by the
-- linter, plus two composite indexes for the hottest list queries
-- (notifications feed, chat messages). Drops the duplicate index on
-- challenge_definitions.
--
-- NOTE: the audit plan asked for idx_chats_updated on chats(updated_at),
-- but chats has no updated_at column — its unindexed FK is created_by, so
-- the index targets that instead.
-- =====================================================================

-- Requested FK / query indexes
create index if not exists idx_challenge_definitions_winner
  on public.challenge_definitions(winner_submission_id);

create index if not exists idx_notifications_recipient_created
  on public.notifications(recipient_id, created_at desc);

create index if not exists idx_messages_chat_created
  on public.messages(chat_id, created_at desc);

create index if not exists idx_shares_post
  on public.shares(post_id);

create index if not exists idx_shares_user
  on public.shares(user_id);

create index if not exists idx_chats_created_by
  on public.chats(created_by);

create index if not exists idx_blocked_keywords_blocked_by
  on public.blocked_keywords(blocked_by);

-- Remaining unindexed FKs flagged by the advisor
create index if not exists idx_notifications_sender
  on public.notifications(sender_id);

create index if not exists idx_notifications_post
  on public.notifications(post_id);

create index if not exists idx_messages_shared_post
  on public.messages(shared_post_id);

create index if not exists idx_poll_votes_user
  on public.poll_votes(user_id);

-- Duplicate index on challenge_definitions (identical to
-- idx_challenge_definitions_lifecycle, which is kept).
drop index if exists public.idx_challenge_definitions_status_ends;
