-- =====================================================================
-- Part 33 - Performance: feed visibility/created_at partial index
-- =====================================================================

create index if not exists idx_posts_visibility_created
  on public.posts(visibility, created_at desc)
  where deleted_at is null;
