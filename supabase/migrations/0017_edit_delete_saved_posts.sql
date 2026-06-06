-- =====================================================================
-- Part 19 - Post/comment edits and saved posts
-- =====================================================================
-- Adds edited timestamps, owner edit/delete policies, saved-post
-- bookmarks, and updates explore's RPC shape with the edited timestamp.
-- =====================================================================

alter table public.posts
  add column if not exists updated_at timestamptz;

update public.posts
   set updated_at = created_at
 where updated_at is null;

alter table public.posts
  alter column updated_at set default now(),
  alter column updated_at set not null;

alter table public.comments
  add column if not exists updated_at timestamptz;

update public.comments
   set updated_at = created_at
 where updated_at is null;

alter table public.comments
  alter column updated_at set default now(),
  alter column updated_at set not null;

create index if not exists idx_posts_user_type_created
  on public.posts(user_id, type, created_at desc);

create index if not exists idx_comments_user_created
  on public.comments(user_id, created_at desc);

drop policy if exists "posts_update_self" on public.posts;
create policy "posts_update_self"
  on public.posts for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "posts_delete_self" on public.posts;
create policy "posts_delete_self"
  on public.posts for delete
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "comments_update_owner" on public.comments;
create policy "comments_update_owner"
  on public.comments for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "comments_delete_owner" on public.comments;
create policy "comments_delete_owner"
  on public.comments for delete
  to authenticated
  using ((select auth.uid()) = user_id);

create or replace function public.enforce_owner_post_edit_columns()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if session_user = 'postgres' then
    return new;
  end if;

  if new.id is distinct from old.id
      or new.user_id is distinct from old.user_id
      or new.type is distinct from old.type
      or new.challenge_keyword is distinct from old.challenge_keyword
      or new.challenge_definition_id is distinct from old.challenge_definition_id
      or new.media_urls is distinct from old.media_urls
      or new.media_types is distinct from old.media_types
      or new.comments_disabled is distinct from old.comments_disabled
      or new.location is distinct from old.location
      or new.created_at is distinct from old.created_at then
    raise exception 'Only caption and visibility can be edited';
  end if;

  if new.caption is distinct from old.caption
      or new.visibility is distinct from old.visibility then
    new.updated_at := now();
  end if;

  return new;
end;
$$;

drop trigger if exists enforce_owner_post_edit_columns on public.posts;
create trigger enforce_owner_post_edit_columns
  before update on public.posts
  for each row
  execute function public.enforce_owner_post_edit_columns();

create or replace function public.enforce_owner_comment_edit_columns()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if session_user = 'postgres' then
    return new;
  end if;

  if new.id is distinct from old.id
      or new.user_id is distinct from old.user_id
      or new.post_id is distinct from old.post_id
      or new.created_at is distinct from old.created_at then
    raise exception 'Only comment content can be edited';
  end if;

  if new.content is distinct from old.content then
    new.updated_at := now();
  end if;

  return new;
end;
$$;

drop trigger if exists enforce_owner_comment_edit_columns on public.comments;
create trigger enforce_owner_comment_edit_columns
  before update on public.comments
  for each row
  execute function public.enforce_owner_comment_edit_columns();

create table if not exists public.saved_posts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  post_id uuid not null references public.posts(id) on delete cascade,
  saved_at timestamptz not null default now()
);

create unique index if not exists idx_saved_posts_user_post_unique
  on public.saved_posts(user_id, post_id);

create index if not exists idx_saved_posts_user_saved_at
  on public.saved_posts(user_id, saved_at desc);

create index if not exists idx_saved_posts_post_id
  on public.saved_posts(post_id);

alter table public.saved_posts enable row level security;

drop policy if exists "saved_posts_select_own" on public.saved_posts;
create policy "saved_posts_select_own"
  on public.saved_posts for select
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "saved_posts_insert_own" on public.saved_posts;
create policy "saved_posts_insert_own"
  on public.saved_posts for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "saved_posts_delete_own" on public.saved_posts;
create policy "saved_posts_delete_own"
  on public.saved_posts for delete
  to authenticated
  using ((select auth.uid()) = user_id);

do $$
begin
  begin
    alter publication supabase_realtime add table public.saved_posts;
  exception
    when duplicate_object then null;
    when undefined_object then
      raise notice 'supabase_realtime publication is unavailable.';
  end;
end $$;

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
  profiles                jsonb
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
