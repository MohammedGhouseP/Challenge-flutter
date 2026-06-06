-- =====================================================================
-- Part 23 - Stories, pinned posts, and comment threads
-- =====================================================================

alter table public.posts
  add column if not exists is_pinned boolean not null default false;

alter table public.profiles
  add column if not exists pinned_post_id uuid
  references public.posts(id) on delete set null;

alter table public.comments
  add column if not exists parent_comment_id uuid
  references public.comments(id) on delete cascade;

alter table public.comments
  add column if not exists reply_count int not null default 0;

alter table public.comments
  drop constraint if exists comments_parent_not_self_check;

alter table public.comments
  add constraint comments_parent_not_self_check
  check (parent_comment_id is null or parent_comment_id <> id);

alter table public.comments
  drop constraint if exists comments_reply_count_check;

alter table public.comments
  add constraint comments_reply_count_check
  check (reply_count >= 0);

create index if not exists idx_posts_user_pinned_created
  on public.posts(user_id, is_pinned desc, created_at desc);

create index if not exists idx_profiles_pinned_post
  on public.profiles(pinned_post_id)
  where pinned_post_id is not null;

create index if not exists idx_comments_post_parent_created
  on public.comments(post_id, parent_comment_id, created_at);

create index if not exists idx_comments_parent
  on public.comments(parent_comment_id)
  where parent_comment_id is not null;

create table if not exists public.stories (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles(id) on delete cascade,
  media_url   text not null,
  media_type  text not null check (media_type in ('image', 'video')),
  caption     text,
  views_count int not null default 0 check (views_count >= 0),
  expires_at  timestamptz not null default (now() + interval '24 hours'),
  created_at  timestamptz not null default now()
);

create table if not exists public.story_views (
  story_id   uuid not null references public.stories(id) on delete cascade,
  viewer_id  uuid not null references public.profiles(id) on delete cascade,
  viewed_at  timestamptz not null default now(),
  primary key (story_id, viewer_id)
);

create index if not exists idx_stories_user_expires_created
  on public.stories(user_id, expires_at desc, created_at desc);

create index if not exists idx_stories_expires
  on public.stories(expires_at);

create index if not exists idx_story_views_viewer
  on public.story_views(viewer_id, viewed_at desc);

create or replace function public.enforce_owner_post_edit_columns()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if current_user = 'postgres' then
    return new;
  end if;

  if new.id is distinct from old.id
      or new.user_id is distinct from old.user_id
      or new.type is distinct from old.type
      or new.challenge_keyword is distinct from old.challenge_keyword
      or new.challenge_definition_id is distinct from old.challenge_definition_id
      or new.media_urls is distinct from old.media_urls
      or new.media_types is distinct from old.media_types
      or new.likes_count is distinct from old.likes_count
      or new.comments_count is distinct from old.comments_count
      or new.shares_count is distinct from old.shares_count
      or new.comments_disabled is distinct from old.comments_disabled
      or new.location is distinct from old.location
      or new.deleted_at is distinct from old.deleted_at
      or new.created_at is distinct from old.created_at then
    raise exception 'Only caption, visibility, and pinned state can be edited';
  end if;

  if new.caption is distinct from old.caption
      or new.visibility is distinct from old.visibility then
    new.updated_at := now();
  end if;

  return new;
end;
$$;

create or replace function public.enforce_owner_comment_edit_columns()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if current_user = 'postgres' then
    return new;
  end if;

  if new.id is distinct from old.id
      or new.user_id is distinct from old.user_id
      or new.post_id is distinct from old.post_id
      or new.parent_comment_id is distinct from old.parent_comment_id
      or new.likes_count is distinct from old.likes_count
      or new.reply_count is distinct from old.reply_count
      or new.created_at is distinct from old.created_at then
    raise exception 'Only comment content can be edited';
  end if;

  if new.content is distinct from old.content then
    new.updated_at := now();
  end if;

  return new;
end;
$$;

create or replace function public.update_comment_reply_count()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'INSERT' and new.parent_comment_id is not null then
    update public.comments
       set reply_count = reply_count + 1
     where id = new.parent_comment_id;
    return new;
  end if;

  if tg_op = 'DELETE' and old.parent_comment_id is not null then
    update public.comments
       set reply_count = greatest(reply_count - 1, 0)
     where id = old.parent_comment_id;
    return old;
  end if;

  return new;
end;
$$;

revoke execute on function public.update_comment_reply_count()
  from public, anon, authenticated;

drop trigger if exists trg_comment_reply_count on public.comments;
create trigger trg_comment_reply_count
  after insert or delete on public.comments
  for each row execute function public.update_comment_reply_count();

create or replace function public.validate_comment_parent()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_parent_post_id uuid;
  v_parent_parent_id uuid;
begin
  if new.parent_comment_id is null then
    return new;
  end if;

  select post_id, parent_comment_id
    into v_parent_post_id, v_parent_parent_id
    from public.comments
   where id = new.parent_comment_id;

  if v_parent_post_id is null then
    raise exception 'Parent comment not found';
  end if;

  if v_parent_post_id <> new.post_id then
    raise exception 'Reply must belong to the same post as its parent';
  end if;

  if v_parent_parent_id is not null then
    raise exception 'Nested replies are not supported';
  end if;

  return new;
end;
$$;

revoke execute on function public.validate_comment_parent()
  from public, anon, authenticated;

drop trigger if exists validate_comment_parent on public.comments;
create trigger validate_comment_parent
  before insert or update of parent_comment_id on public.comments
  for each row execute function public.validate_comment_parent();

create or replace function public.update_story_view_count()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.stories
     set views_count = views_count + 1
   where id = new.story_id
     and user_id <> new.viewer_id;
  return new;
end;
$$;

revoke execute on function public.update_story_view_count()
  from public, anon, authenticated;

drop trigger if exists trg_story_view_count on public.story_views;
create trigger trg_story_view_count
  after insert on public.story_views
  for each row execute function public.update_story_view_count();

create or replace function public.set_pinned_post(p_post_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := (select auth.uid());
begin
  if v_uid is null then
    raise exception 'Not signed in';
  end if;

  if p_post_id is null then
    update public.posts
       set is_pinned = false
     where user_id = v_uid
       and is_pinned;

    update public.profiles
       set pinned_post_id = null
     where id = v_uid;

    return;
  end if;

  if not exists (
    select 1
      from public.posts p
     where p.id = p_post_id
       and p.user_id = v_uid
       and p.type = 'post'
       and p.deleted_at is null
  ) then
    raise exception 'Post not found or cannot be pinned';
  end if;

  update public.posts
     set is_pinned = false
   where user_id = v_uid
     and is_pinned
     and id <> p_post_id;

  update public.posts
     set is_pinned = true
   where id = p_post_id
     and user_id = v_uid;

  update public.profiles
     set pinned_post_id = p_post_id
   where id = v_uid;
end;
$$;

revoke execute on function public.set_pinned_post(uuid)
  from public, anon;
grant execute on function public.set_pinned_post(uuid) to authenticated;

create or replace function public.validate_profile_pinned_post()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.pinned_post_id is null then
    return new;
  end if;

  if not exists (
    select 1
      from public.posts p
     where p.id = new.pinned_post_id
       and p.user_id = new.id
       and p.type = 'post'
       and p.deleted_at is null
  ) then
    raise exception 'Pinned post must belong to the profile owner';
  end if;

  return new;
end;
$$;

revoke execute on function public.validate_profile_pinned_post()
  from public, anon, authenticated;

drop trigger if exists validate_profile_pinned_post on public.profiles;
create trigger validate_profile_pinned_post
  before insert or update of pinned_post_id on public.profiles
  for each row execute function public.validate_profile_pinned_post();

alter table public.stories enable row level security;
alter table public.story_views enable row level security;

drop policy if exists "stories_select_visible" on public.stories;
create policy "stories_select_visible"
  on public.stories for select
  using (
    expires_at > now()
    and (
      user_id = (select auth.uid())
      or exists (
        select 1
          from public.follows f
         where f.follower_id = (select auth.uid())
           and f.following_id = stories.user_id
      )
    )
  );

drop policy if exists "stories_insert_owner" on public.stories;
create policy "stories_insert_owner"
  on public.stories for insert
  to authenticated
  with check (user_id = (select auth.uid()));

drop policy if exists "stories_delete_owner" on public.stories;
create policy "stories_delete_owner"
  on public.stories for delete
  to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists "story_views_select_visible" on public.story_views;
create policy "story_views_select_visible"
  on public.story_views for select
  using (
    viewer_id = (select auth.uid())
    or exists (
      select 1
        from public.stories s
       where s.id = story_views.story_id
         and s.user_id = (select auth.uid())
    )
  );

drop policy if exists "story_views_insert_self" on public.story_views;
create policy "story_views_insert_self"
  on public.story_views for insert
  to authenticated
  with check (
    viewer_id = (select auth.uid())
    and exists (
      select 1
        from public.stories s
       where s.id = story_views.story_id
         and s.expires_at > now()
         and (
           s.user_id = (select auth.uid())
           or exists (
             select 1
               from public.follows f
              where f.follower_id = (select auth.uid())
                and f.following_id = s.user_id
           )
         )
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
      'comment_reply',
      'follow',
      'challenge',
      'share',
      'challenge_winner',
      'challenge_voting_started',
      'challenge_ending_soon',
      'post_tag'
    )
  );

do $$
begin
  begin
    alter publication supabase_realtime add table public.stories;
  exception
    when duplicate_object then null;
    when undefined_object then null;
  end;

  begin
    alter publication supabase_realtime add table public.story_views;
  exception
    when duplicate_object then null;
    when undefined_object then null;
  end;
end $$;

do $$
begin
  begin
    create extension if not exists pg_cron;
  exception
    when others then
      raise notice 'pg_cron extension could not be created: %', sqlerrm;
  end;

  if exists (select 1 from pg_namespace where nspname = 'cron') then
    begin
      perform cron.unschedule(jobid)
        from cron.job
       where jobname = 'delete-expired-stories-hourly';

      perform cron.schedule(
        'delete-expired-stories-hourly',
        '0 * * * *',
        $job$delete from public.stories where expires_at < now();$job$
      );
    exception
      when others then
        raise notice 'pg_cron job could not be scheduled: %', sqlerrm;
    end;
  else
    raise notice 'pg_cron is unavailable; schedule story expiry cleanup manually.';
  end if;
exception
  when invalid_schema_name or undefined_table or undefined_function then
    raise notice 'pg_cron schema is unavailable; schedule story expiry cleanup manually.';
end $$;
