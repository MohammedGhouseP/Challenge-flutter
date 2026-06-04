-- =====================================================================
-- Part 12 — Realtime publications for the admin dashboard
-- =====================================================================
-- The admin app's dashboard subscribes to:
--   * profiles INSERT  → "New user joined" toast
--   * posts INSERT     → bump the posts_today stat (already wired in 0001)
--   * challenges UPDATE→ "🔥 trending" toast
--
-- 0001 only added messages / notifications / posts to supabase_realtime,
-- so the profiles + challenges hooks would silently fail. Adding them
-- here. `add table` raises on duplicate, so guard with DO blocks for
-- idempotent replays.
-- =====================================================================

do $$
begin
  begin
    alter publication supabase_realtime add table public.profiles;
  exception when duplicate_object then null;
  end;

  begin
    alter publication supabase_realtime add table public.challenges;
  exception when duplicate_object then null;
  end;
end $$;
