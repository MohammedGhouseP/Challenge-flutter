-- =====================================================================
-- Part 17 - Post options: comments and location
-- =====================================================================
-- Backs existing create-post UI with real columns and blocks comment
-- inserts server-side when comments are disabled.
-- =====================================================================

alter table public.posts
  add column if not exists comments_disabled boolean not null default false;

alter table public.posts
  add column if not exists location text;

alter table public.posts
  drop constraint if exists posts_location_length_check;

alter table public.posts
  add constraint posts_location_length_check
  check (location is null or length(location) <= 100);

drop policy if exists "comments_select_all" on public.comments;
drop policy if exists "comments_select_visible" on public.comments;
create policy "comments_select_visible"
  on public.comments for select
  using (public.can_view_post(post_id, (select auth.uid())));

drop policy if exists "comments_insert_authed" on public.comments;
create policy "comments_insert_authed"
  on public.comments for insert
  to authenticated
  with check (
    auth.uid() = user_id
    and public.can_view_post(post_id, (select auth.uid()))
    and not exists (
      select 1
      from public.posts p
      where p.id = post_id
        and p.comments_disabled
    )
  );

drop function if exists public.fn_explore_posts(integer, integer);

create function public.fn_explore_posts(
  p_offset integer default 0,
  p_limit  integer default 9
)
returns table (
  id                uuid,
  user_id           uuid,
  type              text,
  caption           text,
  challenge_keyword text,
  media_urls        text[],
  media_types       text[],
  visibility        text,
  likes_count       int,
  comments_count    int,
  shares_count      int,
  comments_disabled boolean,
  location          text,
  created_at        timestamptz,
  profiles          jsonb
)
language sql
stable
security invoker
set search_path = public
as $$
  select p.id,
         p.user_id,
         p.type,
         p.caption,
         p.challenge_keyword,
         p.media_urls,
         p.media_types,
         p.visibility,
         p.likes_count,
         p.comments_count,
         p.shares_count,
         p.comments_disabled,
         p.location,
         p.created_at,
         to_jsonb(pr.*) as profiles
  from public.posts p
  left join public.profiles pr on pr.id = p.user_id
  where p.visibility = 'public'
    and not exists (
      select 1
      from public.blocks b
      where b.blocker_id = (select auth.uid())
        and b.blocked_id = p.user_id
    )
  order by (p.likes_count    * 0.4
          + p.comments_count * 0.3
          + p.shares_count   * 0.2
          + random()         * 0.1) desc
  offset p_offset
  limit p_limit;
$$;

grant execute on function public.fn_explore_posts(integer, integer)
  to anon, authenticated;
