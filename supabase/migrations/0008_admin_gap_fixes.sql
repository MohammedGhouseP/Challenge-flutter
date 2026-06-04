-- =====================================================================
-- Part 10 — Admin gap fixes
-- =====================================================================
-- Patches the admin RPCs to honour the spec's full contract:
--
--   * fn_admin_delete_post now also removes the post's media from
--     storage.objects so admin deletes don't leak storage.
--   * fn_block_keyword now also sets is_stopped on any matching
--     challenge so the admin UI shows the right status.
--   * fn_challenge_growth         — posts-per-day for a keyword.
--   * fn_challenge_participants   — distinct participant rollups for a
--                                   keyword (used by challenge detail).
--   * fn_admin_list_users         — list profiles + email (joined with
--                                   auth.users). Email isn't on
--                                   profiles, so the admin app needs
--                                   this to populate the Email column.
--   * fn_admin_user_detail        — single profile + email + likes
--                                   received.
-- =====================================================================

-- ---------------------------------------------------------------------
-- fn_admin_delete_post — also wipe storage.
-- Storage URLs look like:
--   https://<project>.supabase.co/storage/v1/object/public/posts/<uid>/<uuid>.<ext>
-- The storage.objects row's `name` column is the part AFTER the bucket
-- segment: `<uid>/<uuid>.<ext>`.
-- ---------------------------------------------------------------------
create or replace function public.fn_admin_delete_post(
  p_post_id uuid,
  p_reason text default null
)
returns void
language plpgsql
security definer
set search_path = public, storage
as $$
declare
  v_media   text[];
  v_url     text;
  v_name    text;
  v_marker  text := '/object/public/posts/';
  v_pos     int;
begin
  perform public._require_admin();

  -- 1. Capture media URLs before the row vanishes.
  select media_urls into v_media from public.posts where id = p_post_id;

  -- 2. Delete the post row. Cascades take care of likes / comments / etc.
  delete from public.posts where id = p_post_id;

  -- 3. Best-effort: remove each media file from the posts bucket. We
  -- intentionally don't fail the whole call if the parse misses — the
  -- audit log is more important than perfect storage cleanup.
  if v_media is not null then
    foreach v_url in array v_media loop
      v_pos := position(v_marker in v_url);
      if v_pos > 0 then
        v_name := substring(v_url from v_pos + length(v_marker));
        -- Strip any querystring (`?v=...` cache busters).
        v_name := split_part(v_name, '?', 1);
        delete from storage.objects
         where bucket_id = 'posts' and name = v_name;
      end if;
    end loop;
  end if;

  -- 4. Audit.
  insert into public.admin_logs (admin_id, action, target_type, target_id, reason)
  values (auth.uid(), 'delete_post', 'post', p_post_id::text, p_reason);
end;
$$;

grant execute on function public.fn_admin_delete_post(uuid, text) to authenticated;

-- ---------------------------------------------------------------------
-- fn_block_keyword — also flag any matching challenge as stopped.
-- ---------------------------------------------------------------------
create or replace function public.fn_block_keyword(
  p_keyword text,
  p_reason text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_keyword text;
begin
  perform public._require_admin();

  v_keyword := lower(trim(p_keyword));
  if v_keyword = '' then
    raise exception 'Keyword is required';
  end if;

  insert into public.blocked_keywords (keyword, reason, blocked_by)
  values (v_keyword, p_reason, auth.uid())
  on conflict (keyword) do update
    set reason     = coalesce(excluded.reason, public.blocked_keywords.reason),
        blocked_by = excluded.blocked_by;

  -- Auto-stop any existing challenge under this keyword so the admin
  -- UI's status flips immediately and consumer fetches see is_stopped.
  update public.challenges
     set is_stopped     = true,
         stopped_at     = now(),
         stopped_reason = coalesce(p_reason, 'keyword blocked')
   where lower(keyword) = v_keyword
     and is_stopped = false;

  insert into public.admin_logs (admin_id, action, target_type, target_id, reason)
  values (auth.uid(), 'block_keyword', 'keyword', v_keyword, p_reason);
end;
$$;

grant execute on function public.fn_block_keyword(text, text) to authenticated;

-- ---------------------------------------------------------------------
-- fn_challenge_growth — posts per day for a given keyword (last 30 days).
-- ---------------------------------------------------------------------
create or replace function public.fn_challenge_growth(p_keyword text)
returns table (day date, count int)
language sql
stable
security definer
set search_path = public
as $$
  with bounded as (
    select generate_series(
      (current_date - interval '29 days')::date,
      current_date,
      interval '1 day'
    )::date as day
  )
  select b.day,
         coalesce(count(p.id), 0)::int
  from bounded b
  left join public.posts p
    on p.created_at::date = b.day
    and p.type = 'challenge'
    and lower(p.challenge_keyword) = lower(p_keyword)
  group by b.day
  order by b.day;
$$;

grant execute on function public.fn_challenge_growth(text) to authenticated;

-- ---------------------------------------------------------------------
-- fn_challenge_participants — distinct posters under a keyword, with
-- post count + first/last activity dates. Joined with profile data.
-- ---------------------------------------------------------------------
create or replace function public.fn_challenge_participants(p_keyword text)
returns table (
  user_id      uuid,
  username     text,
  display_name text,
  avatar_url   text,
  post_count   int,
  first_post   timestamptz,
  last_post    timestamptz
)
language sql
stable
security definer
set search_path = public
as $$
  select p.user_id,
         pr.username,
         pr.display_name,
         pr.avatar_url,
         count(*)::int                  as post_count,
         min(p.created_at)              as first_post,
         max(p.created_at)              as last_post
  from public.posts p
  join public.profiles pr on pr.id = p.user_id
  where p.type = 'challenge'
    and lower(p.challenge_keyword) = lower(p_keyword)
  group by p.user_id, pr.username, pr.display_name, pr.avatar_url
  order by post_count desc;
$$;

grant execute on function public.fn_challenge_participants(text) to authenticated;

-- ---------------------------------------------------------------------
-- fn_admin_list_users — paged profile listing with email from
-- auth.users (admins only).
-- ---------------------------------------------------------------------
create or replace function public.fn_admin_list_users(
  p_search       text default null,
  p_banned_only  boolean default false,
  p_admin_only   boolean default false,
  p_active_only  boolean default false,
  p_offset       int default 0,
  p_limit        int default 20
)
returns table (
  id              uuid,
  username        text,
  display_name    text,
  email           text,
  avatar_url      text,
  bio             text,
  is_private      boolean,
  is_admin        boolean,
  is_banned       boolean,
  banned_at       timestamptz,
  banned_reason   text,
  post_count      int,
  challenge_count int,
  followers_count int,
  following_count int,
  last_active_at  timestamptz,
  created_at      timestamptz
)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  perform public._require_admin();

  return query
  select p.id,
         p.username,
         p.display_name,
         u.email::text,
         p.avatar_url,
         p.bio,
         p.is_private,
         p.is_admin,
         p.is_banned,
         p.banned_at,
         p.banned_reason,
         p.post_count,
         p.challenge_count,
         p.followers_count,
         p.following_count,
         p.last_active_at,
         p.created_at
  from public.profiles p
  left join auth.users u on u.id = p.id
  where (
      p_search is null
      or length(trim(p_search)) = 0
      or p.username ilike '%' || p_search || '%'
      or coalesce(p.display_name, '') ilike '%' || p_search || '%'
      or coalesce(u.email::text, '') ilike '%' || p_search || '%'
    )
    and (not p_banned_only or p.is_banned = true)
    and (not p_admin_only  or p.is_admin  = true)
    and (not p_active_only or p.is_banned = false)
  order by p.created_at desc
  offset p_offset
  limit p_limit;
end;
$$;

grant execute on function public.fn_admin_list_users(
  text, boolean, boolean, boolean, int, int) to authenticated;

-- ---------------------------------------------------------------------
-- fn_admin_user_detail — single user with email + total likes received
-- across all of their posts.
-- ---------------------------------------------------------------------
create or replace function public.fn_admin_user_detail(p_user_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_profile jsonb;
  v_email   text;
  v_likes   int;
begin
  perform public._require_admin();

  select to_jsonb(p) into v_profile from public.profiles p where p.id = p_user_id;
  if v_profile is null then
    raise exception 'User not found';
  end if;

  select u.email::text into v_email from auth.users u where u.id = p_user_id;

  select coalesce(sum(likes_count), 0)::int
    into v_likes
  from public.posts
  where user_id = p_user_id;

  return v_profile
       || jsonb_build_object(
            'email', v_email,
            'likes_received', v_likes
          );
end;
$$;

grant execute on function public.fn_admin_user_detail(uuid) to authenticated;
