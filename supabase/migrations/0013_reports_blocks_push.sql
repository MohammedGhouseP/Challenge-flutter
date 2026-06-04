-- =====================================================================
-- Part 15 - Reports intake, user blocks, and push notification tokens
-- =====================================================================
-- Tightens report creation to an RPC-only path, adds user blocking, and
-- stores FCM registration tokens. Push delivery is performed by the
-- send-push-notification Edge Function through a notifications INSERT
-- Database Webhook configured after deployment.
-- =====================================================================

-- ---------------------------------------------------------------------
-- REPORTS
-- ---------------------------------------------------------------------

do $$
begin
  if not exists (select 1 from pg_type where typname = 'report_target_type') then
    create type public.report_target_type as enum ('post', 'comment', 'user', 'message');
  end if;
  if not exists (select 1 from pg_type where typname = 'report_reason') then
    create type public.report_reason as enum (
      'spam',
      'harassment',
      'inappropriate',
      'dangerous',
      'fake'
    );
  end if;
end $$;

drop trigger if exists prepare_report_before_insert on public.reports;

alter table public.reports
  drop constraint if exists reports_target_type_check;
alter table public.reports
  drop constraint if exists reports_reason_length_check;

alter table public.reports
  alter column target_type type public.report_target_type
    using target_type::public.report_target_type,
  alter column reason type public.report_reason
    using (
      case
        when reason in ('spam', 'harassment', 'inappropriate', 'dangerous', 'fake')
          then reason::public.report_reason
        else 'inappropriate'::public.report_reason
      end
    );

drop index if exists public.idx_reports_one_pending_per_reporter_target;
create unique index if not exists idx_reports_one_per_reporter_target
  on public.reports(reporter_id, target_type, target_id);

create or replace function public.prepare_report_insert()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_target_user_id uuid;
begin
  new.status := 'pending';
  new.resolved_by := null;
  new.resolved_at := null;
  new.resolution_action := null;
  new.admin_note := null;

  case new.target_type
    when 'user' then
      select p.id into v_target_user_id
      from public.profiles p
      where p.id = new.target_id;
    when 'post' then
      select p.user_id into v_target_user_id
      from public.posts p
      where p.id = new.target_id
        and public.can_view_post(p.id, new.reporter_id);
    when 'comment' then
      select c.user_id into v_target_user_id
      from public.comments c
      where c.id = new.target_id
        and public.can_view_post(c.post_id, new.reporter_id);
    when 'message' then
      select m.sender_id into v_target_user_id
      from public.messages m
      where m.id = new.target_id
        and public.is_chat_member(m.chat_id, new.reporter_id);
  end case;

  if v_target_user_id is null then
    raise exception 'Reported target not found or is not visible';
  end if;
  if v_target_user_id = new.reporter_id then
    raise exception 'You cannot report your own content';
  end if;

  new.target_user_id := v_target_user_id;
  return new;
end;
$$;

revoke execute on function public.prepare_report_insert() from public, anon, authenticated;

create trigger prepare_report_before_insert
  before insert on public.reports
  for each row execute function public.prepare_report_insert();

drop policy if exists "reports_insert_self" on public.reports;
revoke insert on table public.reports from anon, authenticated;

create or replace function public.fn_submit_report(
  p_target_type public.report_target_type,
  p_target_id uuid,
  p_reason public.report_reason
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_reporter_id uuid := auth.uid();
  v_report_id uuid;
begin
  if v_reporter_id is null then
    raise exception 'Authentication required';
  end if;
  if p_target_id is null then
    raise exception 'Reported target is required';
  end if;

  if (
    select count(*)
    from public.reports
    where reporter_id = v_reporter_id
      and created_at >= now() - interval '1 hour'
  ) >= 10 then
    raise exception 'Too many reports. Please try again later.';
  end if;

  insert into public.reports (reporter_id, target_type, target_id, reason)
  values (v_reporter_id, p_target_type, p_target_id, p_reason)
  returning id into v_report_id;

  return v_report_id;
exception
  when unique_violation then
    raise exception 'You already reported this item';
end;
$$;

revoke execute on function public.fn_submit_report(
  public.report_target_type,
  uuid,
  public.report_reason
) from public, anon;
grant execute on function public.fn_submit_report(
  public.report_target_type,
  uuid,
  public.report_reason
) to authenticated;

-- Recreate the resolver because reports.reason is now an enum.
create or replace function public.fn_resolve_report(
  p_report_id uuid,
  p_action text,
  p_admin_note text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_report public.reports%rowtype;
  v_target_user_id uuid;
  v_note text;
begin
  perform public._require_admin();

  if p_action is null or p_action not in ('warn', 'ban', 'delete', 'dismiss') then
    raise exception 'Unsupported report action';
  end if;

  select * into v_report
  from public.reports
  where id = p_report_id
  for update;

  if not found then
    raise exception 'Report not found';
  end if;
  if v_report.status <> 'pending' then
    raise exception 'Report is already resolved';
  end if;

  v_note := nullif(trim(p_admin_note), '');
  v_target_user_id := v_report.target_user_id;

  if v_target_user_id is null then
    case v_report.target_type
      when 'user' then
        v_target_user_id := v_report.target_id;
      when 'post' then
        select user_id into v_target_user_id
        from public.posts where id = v_report.target_id;
      when 'comment' then
        select user_id into v_target_user_id
        from public.comments where id = v_report.target_id;
      when 'message' then
        select sender_id into v_target_user_id
        from public.messages where id = v_report.target_id;
    end case;
  end if;

  case p_action
    when 'warn' then
      if v_target_user_id is null then
        raise exception 'Reported user no longer exists';
      end if;
      perform public.fn_warn_user(
        v_target_user_id,
        coalesce(v_note, v_report.reason::text)
      );
    when 'ban' then
      if v_target_user_id is null then
        raise exception 'Reported user no longer exists';
      end if;
      perform public.fn_ban_user(
        v_target_user_id,
        coalesce(v_note, v_report.reason::text)
      );
    when 'delete' then
      case v_report.target_type
        when 'post' then
          perform public.fn_admin_delete_post(v_report.target_id, v_note);
        when 'comment' then
          perform public.fn_admin_delete_comment(v_report.target_id, v_note);
        when 'message' then
          perform public.fn_admin_delete_message(v_report.target_id, v_note);
        else
          raise exception 'This report does not target deletable content';
      end case;
    when 'dismiss' then
      null;
  end case;

  update public.reports
     set status = case when p_action = 'dismiss' then 'dismissed' else 'resolved' end,
         resolved_by = auth.uid(),
         resolved_at = now(),
         resolution_action = p_action,
         admin_note = v_note,
         target_user_id = coalesce(target_user_id, v_target_user_id)
   where id = p_report_id;

  insert into public.admin_logs (admin_id, action, target_type, target_id, reason)
  values (auth.uid(), 'resolve_report_' || p_action, 'report', p_report_id::text, v_note);
end;
$$;

grant execute on function public.fn_resolve_report(uuid, text, text) to authenticated;

-- ---------------------------------------------------------------------
-- BLOCKS
-- ---------------------------------------------------------------------

create table if not exists public.blocks (
  id          uuid primary key default gen_random_uuid(),
  blocker_id  uuid not null references public.profiles(id) on delete cascade,
  blocked_id  uuid not null references public.profiles(id) on delete cascade,
  created_at  timestamptz not null default now(),
  constraint blocks_distinct_users_check check (blocker_id <> blocked_id),
  constraint blocks_blocker_blocked_key unique (blocker_id, blocked_id)
);

create index if not exists idx_blocks_blocked_id on public.blocks(blocked_id);

alter table public.blocks enable row level security;

drop policy if exists "blocks_select_involved" on public.blocks;
create policy "blocks_select_involved"
  on public.blocks for select
  to authenticated
  using (
    (select auth.uid()) = blocker_id
    or (select auth.uid()) = blocked_id
  );

drop policy if exists "blocks_insert_self" on public.blocks;
create policy "blocks_insert_self"
  on public.blocks for insert
  to authenticated
  with check ((select auth.uid()) = blocker_id);

drop policy if exists "blocks_delete_self" on public.blocks;
create policy "blocks_delete_self"
  on public.blocks for delete
  to authenticated
  using ((select auth.uid()) = blocker_id);

create or replace function public.cleanup_follows_after_block()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  delete from public.follows
  where (follower_id = new.blocker_id and following_id = new.blocked_id)
     or (follower_id = new.blocked_id and following_id = new.blocker_id);
  return new;
end;
$$;

revoke execute on function public.cleanup_follows_after_block() from public, anon, authenticated;

drop trigger if exists cleanup_follows_after_block_insert on public.blocks;
create trigger cleanup_follows_after_block_insert
  after insert on public.blocks
  for each row execute function public.cleanup_follows_after_block();

drop policy if exists "profiles_select_all" on public.profiles;
drop policy if exists "profiles_select_visible" on public.profiles;
create policy "profiles_select_visible"
  on public.profiles for select
  using (
    not exists (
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
    where p.id = p_post_id
      and (
        p.visibility = 'public'
        or p.user_id = p_viewer
        or exists (
          select 1 from public.follows f
          where f.follower_id = p_viewer and f.following_id = p.user_id
        )
      )
      and not exists (
        select 1
        from public.blocks b
        where (b.blocker_id = p_viewer and b.blocked_id = p.user_id)
           or (b.blocker_id = p.user_id and b.blocked_id = p_viewer)
      )
  );
$$;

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

grant execute on function public.fn_explore_posts(integer, integer) to anon, authenticated;

-- ---------------------------------------------------------------------
-- DEVICE TOKENS
-- ---------------------------------------------------------------------

do $$
begin
  if not exists (select 1 from pg_type where typname = 'device_platform') then
    create type public.device_platform as enum ('ios', 'android');
  end if;
end $$;

create table if not exists public.device_tokens (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles(id) on delete cascade,
  token       text not null,
  platform    public.device_platform not null,
  updated_at  timestamptz not null default now(),
  constraint device_tokens_token_length_check check (length(trim(token)) > 0),
  constraint device_tokens_user_token_key unique (user_id, token)
);

create index if not exists idx_device_tokens_user_id
  on public.device_tokens(user_id);

alter table public.device_tokens enable row level security;

drop policy if exists "device_tokens_select_self" on public.device_tokens;
create policy "device_tokens_select_self"
  on public.device_tokens for select
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "device_tokens_insert_self" on public.device_tokens;
create policy "device_tokens_insert_self"
  on public.device_tokens for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "device_tokens_update_self" on public.device_tokens;
create policy "device_tokens_update_self"
  on public.device_tokens for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "device_tokens_delete_self" on public.device_tokens;
create policy "device_tokens_delete_self"
  on public.device_tokens for delete
  to authenticated
  using ((select auth.uid()) = user_id);

create or replace function public.touch_device_token_updated_at()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists touch_device_token_updated_at on public.device_tokens;
create trigger touch_device_token_updated_at
  before update on public.device_tokens
  for each row execute function public.touch_device_token_updated_at();
