-- =====================================================================
-- Part 25 - Onboarding and account settings
-- =====================================================================

alter table public.profiles
  add column if not exists interests text[] not null default '{}';

alter table public.profiles
  add column if not exists onboarding_complete boolean not null default false;

alter table public.profiles
  add column if not exists deletion_scheduled_at timestamptz;

alter table public.profiles
  alter column notification_preferences set default '{
    "push_notifications": true,
    "likes": true,
    "comments": true,
    "follows": true,
    "challenge_calls": true,
    "challenge_updates": true,
    "messages": true,
    "challenge_winner": true
  }'::jsonb;

update public.profiles
   set notification_preferences =
       coalesce(notification_preferences, '{}'::jsonb)
       || '{"push_notifications": true, "challenge_winner": true}'::jsonb
 where notification_preferences is null
    or not notification_preferences ? 'push_notifications'
    or not notification_preferences ? 'challenge_winner';

create index if not exists idx_profiles_onboarding_incomplete
  on public.profiles(id)
  where onboarding_complete = false;

create index if not exists idx_profiles_deletion_scheduled
  on public.profiles(deletion_scheduled_at)
  where deletion_scheduled_at is not null;

drop policy if exists "profiles_select_all" on public.profiles;
drop policy if exists "profiles_select_visible" on public.profiles;
create policy "profiles_select_visible"
  on public.profiles for select
  using (
    (
      deletion_scheduled_at is null
      or id = (select auth.uid())
    )
    and not exists (
      select 1
      from public.blocks b
      where b.blocker_id = profiles.id
        and b.blocked_id = (select auth.uid())
    )
  );

drop policy if exists "posts_select_visible" on public.posts;
create policy "posts_select_visible"
  on public.posts for select
  using (
    (
      visibility = 'public'
      or user_id = (select auth.uid())
      or exists (
        select 1 from public.follows f
        where f.follower_id = (select auth.uid())
          and f.following_id = posts.user_id
      )
    )
    and not exists (
      select 1
      from public.profiles owner_profile
      where owner_profile.id = posts.user_id
        and owner_profile.deletion_scheduled_at is not null
        and posts.user_id <> (select auth.uid())
    )
    and not exists (
      select 1
      from public.blocks b
      where (
        b.blocker_id = (select auth.uid())
        and b.blocked_id = posts.user_id
      ) or (
        b.blocker_id = posts.user_id
        and b.blocked_id = (select auth.uid())
      )
    )
  );

create or replace function public.can_view_post(p_post_id uuid, p_viewer uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.posts p
    left join public.profiles owner_profile on owner_profile.id = p.user_id
    where p.id = p_post_id
      and (
        p.visibility = 'public'
        or p.user_id = p_viewer
        or exists (
          select 1 from public.follows f
          where f.follower_id = p_viewer and f.following_id = p.user_id
        )
      )
      and (
        owner_profile.deletion_scheduled_at is null
        or p.user_id = p_viewer
      )
      and not exists (
        select 1
        from public.blocks b
        where (b.blocker_id = p_viewer and b.blocked_id = p.user_id)
           or (b.blocker_id = p.user_id and b.blocked_id = p_viewer)
      )
  );
$$;

create or replace function public.schedule_account_deletion()
returns timestamptz
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_delete_at timestamptz := now() + interval '30 days';
begin
  if v_uid is null then
    raise exception 'Not signed in';
  end if;

  update public.profiles
     set deletion_scheduled_at = v_delete_at
   where id = v_uid;

  return v_delete_at;
end;
$$;

revoke all on function public.schedule_account_deletion() from public;
grant execute on function public.schedule_account_deletion() to authenticated;

create or replace function public.cancel_account_deletion()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'Not signed in';
  end if;

  update public.profiles
     set deletion_scheduled_at = null
   where id = v_uid
     and deletion_scheduled_at is not null;
end;
$$;

revoke all on function public.cancel_account_deletion() from public;
grant execute on function public.cancel_account_deletion() to authenticated;

create or replace function public.delete_expired_scheduled_accounts()
returns integer
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_count integer;
begin
  with deleted as (
    delete from auth.users u
     where exists (
       select 1
         from public.profiles p
        where p.id = u.id
          and p.deletion_scheduled_at <= now()
     )
    returning 1
  )
  select count(*) into v_count from deleted;

  return coalesce(v_count, 0);
end;
$$;

revoke all on function public.delete_expired_scheduled_accounts()
  from public, anon, authenticated;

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
       where jobname = 'hard-delete-scheduled-accounts-daily';

      perform cron.schedule(
        'hard-delete-scheduled-accounts-daily',
        '17 3 * * *',
        $job$select public.delete_expired_scheduled_accounts();$job$
      );
    exception
      when others then
        raise notice 'pg_cron job could not be scheduled: %', sqlerrm;
    end;
  else
    raise notice 'pg_cron is unavailable; schedule account deletion cleanup manually.';
  end if;
exception
  when invalid_schema_name or undefined_table or undefined_function then
    raise notice 'pg_cron schema is unavailable; schedule account deletion cleanup manually.';
end $$;
