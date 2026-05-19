-- =====================================================================
-- Part 3 — Explore helpers
-- =====================================================================
-- A weighted ranking RPC for the discover grid. Random component is
-- small (0.1 weight) so pagination is mostly stable across calls.
-- =====================================================================

create or replace function public.fn_explore_posts(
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
         p.created_at,
         to_jsonb(pr.*) as profiles
  from public.posts p
  left join public.profiles pr on pr.id = p.user_id
  where p.visibility = 'public'
  order by (p.likes_count    * 0.4
          + p.comments_count * 0.3
          + p.shares_count   * 0.2
          + random()         * 0.1) desc
  offset p_offset
  limit p_limit;
$$;

grant execute on function public.fn_explore_posts(integer, integer) to anon, authenticated;
