-- =====================================================================
-- Part 13 - Admin reports queue
-- =====================================================================
-- Adds the reports queue, admin detail/moderation RPCs, and a real
-- reports_pending dashboard counter.
-- =====================================================================

create table if not exists public.reports (
  id                 uuid primary key default gen_random_uuid(),
  reporter_id        uuid not null references public.profiles(id) on delete cascade,
  target_type        text not null check (target_type in ('post', 'comment', 'user', 'message')),
  target_id          uuid not null,
  target_user_id     uuid references public.profiles(id) on delete set null,
  reason             text not null,
  status             text not null default 'pending' check (status in ('pending', 'resolved', 'dismissed')),
  created_at         timestamptz not null default now(),
  resolved_by        uuid references public.profiles(id),
  resolved_at        timestamptz,
  resolution_action  text check (resolution_action in ('warn', 'ban', 'delete', 'dismiss')),
  admin_note         text
);

alter table public.reports
  add column if not exists target_user_id uuid references public.profiles(id) on delete set null;

alter table public.reports
  drop constraint if exists reports_reason_length_check;
alter table public.reports
  add constraint reports_reason_length_check
  check (length(trim(reason)) between 1 and 500);

alter table public.reports
  drop constraint if exists reports_admin_note_length_check;
alter table public.reports
  add constraint reports_admin_note_length_check
  check (admin_note is null or length(admin_note) <= 500);

alter table public.reports
  drop constraint if exists reports_resolution_state_check;
alter table public.reports
  add constraint reports_resolution_state_check
  check (
    (
      status = 'pending'
      and resolved_by is null
      and resolved_at is null
      and resolution_action is null
      and admin_note is null
    )
    or (
      status = 'dismissed'
      and resolved_by is not null
      and resolved_at is not null
      and resolution_action = 'dismiss'
    )
    or (
      status = 'resolved'
      and resolved_by is not null
      and resolved_at is not null
      and resolution_action in ('warn', 'ban', 'delete')
    )
  );

create index if not exists idx_reports_status_created
  on public.reports(status, created_at desc);
create index if not exists idx_reports_created
  on public.reports(created_at desc);
create index if not exists idx_reports_target
  on public.reports(target_type, target_id);
create index if not exists idx_reports_reporter
  on public.reports(reporter_id);
create index if not exists idx_reports_target_user
  on public.reports(target_user_id);
create index if not exists idx_reports_resolved_by
  on public.reports(resolved_by)
  where resolved_by is not null;
create unique index if not exists idx_reports_one_pending_per_reporter_target
  on public.reports(reporter_id, target_type, target_id)
  where status = 'pending';

alter table public.reports enable row level security;

create or replace function public.prepare_report_insert()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_target_user_id uuid;
begin
  new.reason := trim(new.reason);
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

  new.target_user_id := v_target_user_id;
  return new;
end;
$$;

revoke execute on function public.prepare_report_insert() from public, anon, authenticated;

drop trigger if exists prepare_report_before_insert on public.reports;
create trigger prepare_report_before_insert
  before insert on public.reports
  for each row execute function public.prepare_report_insert();

drop policy if exists "reports_insert_self" on public.reports;
create policy "reports_insert_self"
  on public.reports for insert
  to authenticated
  with check (
    (select auth.uid()) = reporter_id
    and status = 'pending'
    and target_user_id is not null
    and resolved_by is null
    and resolved_at is null
    and resolution_action is null
    and admin_note is null
  );

drop policy if exists "reports_admin_select" on public.reports;
create policy "reports_admin_select"
  on public.reports for select
  to authenticated
  using ((select public.fn_is_admin()));

-- Reports are resolved only through fn_resolve_report so the selected
-- moderation action and queue status change remain atomic.

alter table public.admin_logs
  drop constraint if exists admin_logs_target_type_check;
alter table public.admin_logs
  add constraint admin_logs_target_type_check
  check (target_type in ('user', 'post', 'comment', 'message', 'challenge', 'keyword', 'report'));

-- Correct the historical target type now that admin_logs accepts comment.
create or replace function public.fn_admin_delete_comment(
  p_comment_id uuid,
  p_reason text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public._require_admin();

  delete from public.comments where id = p_comment_id;

  insert into public.admin_logs (admin_id, action, target_type, target_id, reason)
  values (auth.uid(), 'delete_comment', 'comment', p_comment_id::text, p_reason);
end;
$$;

grant execute on function public.fn_admin_delete_comment(uuid, text) to authenticated;

create or replace function public.fn_admin_delete_message(
  p_message_id uuid,
  p_reason text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public._require_admin();

  update public.messages
     set content = null,
         media_url = null,
         is_deleted = true
   where id = p_message_id;

  insert into public.admin_logs (admin_id, action, target_type, target_id, reason)
  values (auth.uid(), 'delete_message', 'message', p_message_id::text, p_reason);
end;
$$;

grant execute on function public.fn_admin_delete_message(uuid, text) to authenticated;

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
        coalesce(v_note, v_report.reason)
      );
    when 'ban' then
      if v_target_user_id is null then
        raise exception 'Reported user no longer exists';
      end if;
      perform public.fn_ban_user(
        v_target_user_id,
        coalesce(v_note, v_report.reason)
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

create or replace function public.fn_admin_report_detail(p_report_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_report public.reports%rowtype;
  v_reporter_username text;
  v_content jsonb;
  v_target_user_id uuid;
  v_content_user_id uuid;
  v_actions jsonb;
begin
  perform public._require_admin();

  select * into v_report
  from public.reports
  where id = p_report_id;

  if not found then
    raise exception 'Report not found';
  end if;

  select username into v_reporter_username
  from public.profiles
  where id = v_report.reporter_id;

  case v_report.target_type
    when 'user' then
      select to_jsonb(p), p.id
        into v_content, v_content_user_id
      from public.profiles p
      where p.id = v_report.target_id;
    when 'post' then
      select to_jsonb(p) || jsonb_build_object('profiles', to_jsonb(owner)), p.user_id
        into v_content, v_content_user_id
      from public.posts p
      left join public.profiles owner on owner.id = p.user_id
      where p.id = v_report.target_id;
    when 'comment' then
      select to_jsonb(c) || jsonb_build_object('profiles', to_jsonb(owner)), c.user_id
        into v_content, v_content_user_id
      from public.comments c
      left join public.profiles owner on owner.id = c.user_id
      where c.id = v_report.target_id;
    when 'message' then
      select to_jsonb(m) || jsonb_build_object('profiles', to_jsonb(sender)), m.sender_id
        into v_content, v_content_user_id
      from public.messages m
      left join public.profiles sender on sender.id = m.sender_id
      where m.id = v_report.target_id;
  end case;

  v_target_user_id := coalesce(v_report.target_user_id, v_content_user_id);

  select coalesce(jsonb_agg(to_jsonb(l) order by l.created_at desc), '[]'::jsonb)
    into v_actions
  from public.admin_logs l
  where l.target_type = 'user'
    and l.target_id = v_target_user_id::text;

  return jsonb_build_object(
    'report',
      to_jsonb(v_report) || jsonb_build_object(
        'reporter_username', coalesce(v_reporter_username, 'unknown')
      ),
    'reported_content', v_content,
    'target_user_id', v_target_user_id,
    'admin_actions', v_actions
  );
end;
$$;

grant execute on function public.fn_admin_report_detail(uuid) to authenticated;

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
      (select count(*) from public.profiles where last_active_at > now() - interval '24 hours'),
    'new_users_7d',
      (select count(*) from public.profiles where created_at > now() - interval '7 days'),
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
      (select count(*) from public.posts where created_at > now() - interval '24 hours'),
    'reports_pending',
      (select count(*) from public.reports where status = 'pending')
  ) into v;

  return v;
end;
$$;

grant execute on function public.fn_dashboard_stats() to authenticated;

do $$
begin
  begin
    alter publication supabase_realtime add table public.reports;
  exception when duplicate_object then null;
  end;
end $$;
