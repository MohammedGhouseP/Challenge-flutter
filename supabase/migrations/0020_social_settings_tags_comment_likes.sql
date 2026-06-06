-- =====================================================================
-- Part 22 - Social settings, post tags, and comment likes
-- =====================================================================

alter table public.profiles
  add column if not exists notification_preferences jsonb
  not null default '{
    "likes": true,
    "comments": true,
    "follows": true,
    "challenge_calls": true,
    "challenge_updates": true,
    "messages": true
  }'::jsonb;

alter table public.comments
  add column if not exists likes_count int not null default 0;

alter table public.comments
  drop constraint if exists comments_likes_count_check;

alter table public.comments
  add constraint comments_likes_count_check
  check (likes_count >= 0);

create table if not exists public.comment_likes (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles(id) on delete cascade,
  comment_id  uuid not null references public.comments(id) on delete cascade,
  created_at  timestamptz not null default now(),
  unique(user_id, comment_id)
);

create index if not exists idx_comment_likes_comment
  on public.comment_likes(comment_id);

create index if not exists idx_comment_likes_user
  on public.comment_likes(user_id);

create table if not exists public.post_tags (
  post_id         uuid not null references public.posts(id) on delete cascade,
  tagged_user_id  uuid not null references public.profiles(id) on delete cascade,
  created_at      timestamptz not null default now(),
  primary key (post_id, tagged_user_id)
);

create index if not exists idx_post_tags_tagged_user
  on public.post_tags(tagged_user_id, created_at desc);

create or replace function public.update_comment_like_count()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'INSERT' then
    update public.comments
       set likes_count = likes_count + 1
     where id = new.comment_id;
    return new;
  end if;

  update public.comments
     set likes_count = greatest(likes_count - 1, 0)
   where id = old.comment_id;
  return old;
end;
$$;

revoke execute on function public.update_comment_like_count()
  from public, anon, authenticated;

drop trigger if exists trg_comment_likes_count on public.comment_likes;
create trigger trg_comment_likes_count
  after insert or delete on public.comment_likes
  for each row execute function public.update_comment_like_count();

alter table public.comment_likes enable row level security;
alter table public.post_tags enable row level security;

drop policy if exists "comment_likes_select_all"
  on public.comment_likes;
create policy "comment_likes_select_all"
  on public.comment_likes for select
  using (true);

drop policy if exists "comment_likes_insert_self"
  on public.comment_likes;
create policy "comment_likes_insert_self"
  on public.comment_likes for insert
  to authenticated
  with check (user_id = (select auth.uid()));

drop policy if exists "comment_likes_delete_self"
  on public.comment_likes;
create policy "comment_likes_delete_self"
  on public.comment_likes for delete
  to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists "post_tags_select_all"
  on public.post_tags;
create policy "post_tags_select_all"
  on public.post_tags for select
  using (true);

drop policy if exists "post_tags_insert_post_owner"
  on public.post_tags;
create policy "post_tags_insert_post_owner"
  on public.post_tags for insert
  to authenticated
  with check (
    exists (
      select 1
        from public.posts p
       where p.id = post_id
         and p.user_id = (select auth.uid())
    )
  );

drop policy if exists "post_tags_delete_post_owner"
  on public.post_tags;
create policy "post_tags_delete_post_owner"
  on public.post_tags for delete
  to authenticated
  using (
    exists (
      select 1
        from public.posts p
       where p.id = post_id
         and p.user_id = (select auth.uid())
    )
  );

alter table public.notifications
  drop constraint if exists notifications_type_check;

alter table public.notifications
  add constraint notifications_type_check
  check (
    type in (
      'like',
      'comment',
      'follow',
      'challenge',
      'share',
      'challenge_winner',
      'challenge_voting_started',
      'challenge_ending_soon',
      'post_tag'
    )
  );

drop function if exists public.fn_explore_posts(integer, integer);

create function public.fn_explore_posts(
  p_offset integer default 0,
  p_limit  integer default 9
)
returns table (
  id                      uuid,
  user_id                 uuid,
  type                    text,
  caption                 text,
  challenge_keyword       text,
  challenge_definition_id uuid,
  media_urls              text[],
  media_types             text[],
  visibility              text,
  likes_count             int,
  comments_count          int,
  shares_count            int,
  comments_disabled       boolean,
  location                text,
  created_at              timestamptz,
  updated_at              timestamptz,
  profiles                jsonb,
  post_tags               jsonb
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
         p.challenge_definition_id,
         p.media_urls,
         p.media_types,
         p.visibility,
         p.likes_count,
         p.comments_count,
         p.shares_count,
         p.comments_disabled,
         p.location,
         p.created_at,
         p.updated_at,
         to_jsonb(pr.*) as profiles,
         coalesce(
           (
             select jsonb_agg(
                      jsonb_build_object('tagged_user', to_jsonb(tp.*))
                      order by pt.created_at
                    )
               from public.post_tags pt
               join public.profiles tp on tp.id = pt.tagged_user_id
              where pt.post_id = p.id
           ),
           '[]'::jsonb
         ) as post_tags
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

do $$
begin
  begin
    alter publication supabase_realtime add table public.comment_likes;
  exception
    when duplicate_object then null;
    when undefined_object then null;
  end;

  begin
    alter publication supabase_realtime add table public.post_tags;
  exception
    when duplicate_object then null;
    when undefined_object then null;
  end;
end $$;
