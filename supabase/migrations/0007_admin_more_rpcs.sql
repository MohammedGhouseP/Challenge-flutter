-- =====================================================================
-- Part 9 — Additional admin RPCs for the standalone admin app
-- =====================================================================
-- Adds the RPCs the admin panel needs that 0006 didn't include:
--   * fn_make_admin / fn_remove_admin   (with self-demote guard)
--   * fn_warn_user                      (log-only, no DB mutation)
--   * fn_delete_comment
--   * fn_drop_challenge                 (deletes posts + challenge + blocks keyword)
-- Plus extends:
--   * fn_unstop_challenge → also removes the keyword from
--     blocked_keywords if it was added there.
-- Plus an RPC for the dashboard:
--   * fn_dashboard_stats                returns the 12 stat counters
--                                       in a single round-trip.
-- All idempotent.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Make / remove admin
-- ---------------------------------------------------------------------

create or replace function public.fn_make_admin(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public._require_admin();

  update public.profiles
     set is_admin = true
   where id = p_user_id;

  insert into public.admin_logs (admin_id, action, target_type, target_id)
  values (auth.uid(), 'make_admin', 'user', p_user_id::text);
end;
$$;

create or replace function public.fn_remove_admin(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public._require_admin();

  if p_user_id = auth.uid() then
    raise exception 'You cannot remove your own admin status';
  end if;

  update public.profiles
     set is_admin = false
   where id = p_user_id;

  insert into public.admin_logs (admin_id, action, target_type, target_id)
  values (auth.uid(), 'remove_admin', 'user', p_user_id::text);
end;
$$;

grant execute on function public.fn_make_admin(uuid)   to authenticated;
grant execute on function public.fn_remove_admin(uuid) to authenticated;

-- ---------------------------------------------------------------------
-- Warn user — pure audit-log entry, no DB mutation.
-- ---------------------------------------------------------------------

create or replace function public.fn_warn_user(p_user_id uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public._require_admin();

  if p_reason is null or length(trim(p_reason)) < 1 then
    raise exception 'Warn reason is required';
  end if;

  insert into public.admin_logs (admin_id, action, target_type, target_id, reason)
  values (auth.uid(), 'warn_user', 'user', p_user_id::text, p_reason);
end;
$$;

grant execute on function public.fn_warn_user(uuid, text) to authenticated;

-- ---------------------------------------------------------------------
-- Delete comment
-- ---------------------------------------------------------------------

create or replace function public.fn_admin_delete_comment(p_comment_id uuid, p_reason text default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public._require_admin();

  delete from public.comments where id = p_comment_id;

  insert into public.admin_logs (admin_id, action, target_type, target_id, reason)
  values (auth.uid(), 'delete_comment', 'post', p_comment_id::text, p_reason);
end;
$$;

grant execute on function public.fn_admin_delete_comment(uuid, text) to authenticated;

-- ---------------------------------------------------------------------
-- Drop challenge — deletes all challenge posts under the keyword,
-- deletes the challenge row, and adds the keyword to blocked_keywords.
-- This is intentionally heavy: it removes user content. The admin app
-- requires "type the keyword to confirm" before calling.
-- ---------------------------------------------------------------------

create or replace function public.fn_drop_challenge(p_challenge_id uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_keyword text;
begin
  perform public._require_admin();

  if p_reason is null or length(trim(p_reason)) < 1 then
    raise exception 'Reason is required to drop a challenge';
  end if;

  select lower(keyword) into v_keyword
  from public.challenges
  where id = p_challenge_id;

  if v_keyword is null then
    raise exception 'Challenge not found';
  end if;

  -- 1. Wipe challenge posts that use this keyword.
  delete from public.posts
   where type = 'challenge'
     and lower(challenge_keyword) = v_keyword;

  -- 2. Drop the challenge row itself.
  delete from public.challenges where id = p_challenge_id;

  -- 3. Permanently block the keyword.
  insert into public.blocked_keywords (keyword, reason, blocked_by)
  values (v_keyword, coalesce(p_reason, 'dropped'), auth.uid())
  on conflict (keyword) do update
    set reason     = excluded.reason,
        blocked_by = excluded.blocked_by;

  -- 4. Audit.
  insert into public.admin_logs (admin_id, action, target_type, target_id, reason)
  values (auth.uid(), 'drop_challenge', 'challenge', v_keyword, p_reason);
end;
$$;

grant execute on function public.fn_drop_challenge(uuid, text) to authenticated;

-- ---------------------------------------------------------------------
-- fn_unstop_challenge — extend to also unblock the keyword. Replaces
-- the version from 0006.
-- ---------------------------------------------------------------------

create or replace function public.fn_unstop_challenge(p_challenge_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_keyword text;
begin
  perform public._require_admin();

  select lower(keyword) into v_keyword
  from public.challenges
  where id = p_challenge_id;

  update public.challenges
     set is_stopped     = false,
         stopped_at     = null,
         stopped_reason = null
   where id = p_challenge_id;

  if v_keyword is not null then
    delete from public.blocked_keywords where lower(keyword) = v_keyword;
  end if;

  insert into public.admin_logs (admin_id, action, target_type, target_id)
  values (auth.uid(), 'unstop_challenge', 'challenge', p_challenge_id::text);
end;
$$;

grant execute on function public.fn_unstop_challenge(uuid) to authenticated;

-- ---------------------------------------------------------------------
-- fn_stop_challenge — extend to ALSO add the keyword to
-- blocked_keywords so no new posts can use it while stopped.
-- ---------------------------------------------------------------------

create or replace function public.fn_stop_challenge(p_challenge_id uuid, p_reason text default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_keyword text;
begin
  perform public._require_admin();

  select lower(keyword) into v_keyword
  from public.challenges
  where id = p_challenge_id;

  update public.challenges
     set is_stopped     = true,
         stopped_at     = now(),
         stopped_reason = p_reason
   where id = p_challenge_id;

  if v_keyword is not null then
    insert into public.blocked_keywords (keyword, reason, blocked_by)
    values (v_keyword, p_reason, auth.uid())
    on conflict (keyword) do update
      set reason     = coalesce(excluded.reason, public.blocked_keywords.reason),
          blocked_by = excluded.blocked_by;
  end if;

  insert into public.admin_logs (admin_id, action, target_type, target_id, reason)
  values (auth.uid(), 'stop_challenge', 'challenge', p_challenge_id::text, p_reason);
end;
$$;

grant execute on function public.fn_stop_challenge(uuid, text) to authenticated;

-- ---------------------------------------------------------------------
-- Dashboard counters — single round-trip.
-- ---------------------------------------------------------------------

create or replace function public.fn_dashboard_stats()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v jsonb;
begin
  perform public._require_admin();

  select jsonb_build_object(
    'total_users',
      (select count(*) from public.profiles),
    'active_users_24h',
      (select count(*) from public.profiles
        where last_active_at > now() - interval '24 hours'),
    'new_users_7d',
      (select count(*) from public.profiles
        where created_at > now() - interval '7 days'),
    'total_posts',
      (select count(*) from public.posts where type = 'post'),
    'total_challenges',
      (select count(*) from public.posts where type = 'challenge'),
    'total_challenge_keywords',
      (select count(*) from public.challenges),
    'trending_challenges',
      (select count(*) from public.challenges where stage = 'trending'),
    'banned_users',
      (select count(*) from public.profiles where is_banned = true),
    'total_messages',
      (select count(*) from public.messages),
    'blocked_keywords',
      (select count(*) from public.blocked_keywords),
    'posts_today',
      (select count(*) from public.posts
        where created_at > now() - interval '24 hours'),
    'reports_pending', 0
  ) into v;

  return v;
end;
$$;

grant execute on function public.fn_dashboard_stats() to authenticated;

-- ---------------------------------------------------------------------
-- Time-series charts for the dashboard.
-- ---------------------------------------------------------------------

create or replace function public.fn_user_growth_30d()
returns table (day date, count int)
language sql
stable
security definer
set search_path = public
as $$
  select gs::date as day,
         coalesce(count(p.id), 0)::int as count
  from generate_series(
    (current_date - interval '29 days')::date,
    current_date,
    interval '1 day'
  ) gs
  left join public.profiles p
    on p.created_at::date = gs::date
  group by gs
  order by gs;
$$;

grant execute on function public.fn_user_growth_30d() to authenticated;

create or replace function public.fn_posts_per_day_7d()
returns table (day date, count int)
language sql
stable
security definer
set search_path = public
as $$
  select gs::date as day,
         coalesce(count(p.id), 0)::int as count
  from generate_series(
    (current_date - interval '6 days')::date,
    current_date,
    interval '1 day'
  ) gs
  left join public.posts p
    on p.created_at::date = gs::date
  group by gs
  order by gs;
$$;

grant execute on function public.fn_posts_per_day_7d() to authenticated;
