-- =====================================================================
-- Part 26 - Add posts.deleted_at
-- =====================================================================
-- Migration 0021 added enforce_owner_post_edit_columns (BEFORE UPDATE on
-- posts), set_pinned_post, and validate_profile_pinned_post. All three
-- reference posts.deleted_at, but no migration ever created the column, so
-- every UPDATE on posts (edit caption/visibility, pin/unpin) raised
-- "record \"new\" has no field deleted_at". Adding the column repairs all
-- three without changing their bodies — they already treat NULL as "live".
-- =====================================================================

alter table public.posts
  add column if not exists deleted_at timestamptz;

create index if not exists idx_posts_deleted_at
  on public.posts(deleted_at)
  where deleted_at is not null;
