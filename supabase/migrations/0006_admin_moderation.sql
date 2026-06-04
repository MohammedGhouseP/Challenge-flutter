-- =====================================================================
-- Part 8 — Admin moderation
-- =====================================================================
-- Adds:
--   * is_admin / is_banned columns on profiles
--   * is_stopped column on challenges
--   * blocked_keywords + admin_logs tables (RLS: admin-only)
--   * ban / blocked-keyword / stopped-challenge BEFORE INSERT triggers
--   * SECURITY DEFINER RPCs for the admin app to call (each verifies
--     auth.uid() is admin and writes an admin_logs row).
-- Idempotent.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Schema additions
-- ---------------------------------------------------------------------
alter table public.profiles add column if not exists is_admin       boolean default false;
alter table public.profiles add column if not exists is_banned      boolean default false;
alter table public.profiles add column if not exists banned_at      timestamptz;
alter table public.profiles add column if not exists banned_reason  text;

alter table public.challenges add column if not exists is_stopped     boolean default false;
alter table public.challenges add column if not exists stopped_reason text;
alter table public.challenges add column if not exists stopped_at     timestamptz;

create table if not exists public.blocked_keywords (
  id          uuid primary key default gen_random_uuid(),
  keyword     text unique not null,
  reason      text,
  blocked_by  uuid references public.profiles(id),
  created_at  timestamptz default now()
);

create table if not exists public.admin_logs (
  id          uuid primary key default gen_random_uuid(),
  admin_id    uuid references public.profiles(id),
  action      text not null,
  target_type text check (target_type in ('user', 'post', 'challenge', 'keyword')),
  target_id   text,
  reason      text,
  created_at  timestamptz default now()
);

create index if not exists idx_admin_logs_admin   on public.admin_logs(admin_id);
create index if not exists idx_admin_logs_created on public.admin_logs(created_at desc);

-- ---------------------------------------------------------------------
-- Grant yourself admin AFTER your profile exists. Run this manually with
-- your real UUID — leaving it commented to keep the migration safe to
-- replay.
--
--   update public.profiles set is_admin = true
--   where id = (select id from auth.users where email = '<your email>');
-- ---------------------------------------------------------------------

-- ---------------------------------------------------------------------
-- RLS on admin tables — only admins see / write.
-- ---------------------------------------------------------------------
alter table public.blocked_keywords enable row level security;
alter table public.admin_logs       enable row level security;

drop policy if exists "blocked_keywords_admin_only" on public.blocked_keywords;
create policy "blocked_keywords_admin_only"
  on public.blocked_keywords
  for all
  using (
    exists (
      select 1 from public.profiles
      where id = auth.uid() and is_admin = true
    )
  )
  with check (
    exists (
      select 1 from public.profiles
      where id = auth.uid() and is_admin = true
    )
  );

drop policy if exists "admin_logs_admin_only" on public.admin_logs;
create policy "admin_logs_admin_only"
  on public.admin_logs
  for all
  using (
    exists (
      select 1 from public.profiles
      where id = auth.uid() and is_admin = true
    )
  )
  with check (
    exists (
      select 1 from public.profiles
      where id = auth.uid() and is_admin = true
    )
  );

-- ---------------------------------------------------------------------
-- Trigger functions — defence in depth. Even if a banned user holds
-- a stale session and tries to insert via REST, these block the write
-- at the DB.
-- ---------------------------------------------------------------------

create or replace function public.check_user_not_banned()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if exists (
    select 1 from public.profiles
    where id = auth.uid() and is_banned = true
  ) then
    raise exception 'User is banned';
  end if;
  return new;
end;
$$;

drop trigger if exists enforce_ban_on_posts    on public.posts;
create trigger enforce_ban_on_posts
  before insert on public.posts
  for each row execute function public.check_user_not_banned();

drop trigger if exists enforce_ban_on_messages on public.messages;
create trigger enforce_ban_on_messages
  before insert on public.messages
  for each row execute function public.check_user_not_banned();

-- Block challenge posts when the keyword is on the block-list OR the
-- challenge row itself is_stopped. Case-insensitive on both sides.
create or replace function public.check_challenge_not_stopped()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_keyword text;
begin
  if new.challenge_keyword is null or new.challenge_keyword = '' then
    return new;
  end if;

  v_keyword := lower(new.challenge_keyword);

  if exists (
    select 1 from public.blocked_keywords
    where lower(keyword) = v_keyword
  ) then
    raise exception 'This challenge keyword is blocked';
  end if;

  if exists (
    select 1 from public.challenges
    where lower(keyword) = v_keyword and is_stopped = true
  ) then
    raise exception 'This challenge has been stopped';
  end if;

  return new;
end;
$$;

drop trigger if exists enforce_blocked_keywords on public.posts;
create trigger enforce_blocked_keywords
  before insert on public.posts
  for each row execute function public.check_challenge_not_stopped();

-- ---------------------------------------------------------------------
-- Admin-only RPC helpers. Each:
--   1. Verifies the caller is admin (raises if not).
--   2. Performs the moderation action.
--   3. Writes an admin_logs row.
-- All run as SECURITY DEFINER so they can bypass the row-level
-- restrictions on profiles/challenges (we only allow these specific
-- mutations, not blanket admin write access on the tables).
-- ---------------------------------------------------------------------

create or replace function public.fn_is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select is_admin from public.profiles where id = auth.uid()),
    false
  );
$$;

grant execute on function public.fn_is_admin() to authenticated;

create or replace function public._require_admin()
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.fn_is_admin() then
    raise exception 'Admin privileges required';
  end if;
end;
$$;

-- ----- Users ---------------------------------------------------------

create or replace function public.fn_ban_user(p_user_id uuid, p_reason text default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public._require_admin();

  update public.profiles
     set is_banned     = true,
         banned_at     = now(),
         banned_reason = p_reason
   where id = p_user_id;

  insert into public.admin_logs (admin_id, action, target_type, target_id, reason)
  values (auth.uid(), 'ban_user', 'user', p_user_id::text, p_reason);
end;
$$;

create or replace function public.fn_unban_user(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public._require_admin();

  update public.profiles
     set is_banned     = false,
         banned_at     = null,
         banned_reason = null
   where id = p_user_id;

  insert into public.admin_logs (admin_id, action, target_type, target_id)
  values (auth.uid(), 'unban_user', 'user', p_user_id::text);
end;
$$;

grant execute on function public.fn_ban_user(uuid, text)  to authenticated;
grant execute on function public.fn_unban_user(uuid)      to authenticated;

-- ----- Challenges ----------------------------------------------------

create or replace function public.fn_stop_challenge(p_challenge_id uuid, p_reason text default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public._require_admin();

  update public.challenges
     set is_stopped     = true,
         stopped_at     = now(),
         stopped_reason = p_reason
   where id = p_challenge_id;

  insert into public.admin_logs (admin_id, action, target_type, target_id, reason)
  values (auth.uid(), 'stop_challenge', 'challenge', p_challenge_id::text, p_reason);
end;
$$;

create or replace function public.fn_unstop_challenge(p_challenge_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public._require_admin();

  update public.challenges
     set is_stopped     = false,
         stopped_at     = null,
         stopped_reason = null
   where id = p_challenge_id;

  insert into public.admin_logs (admin_id, action, target_type, target_id)
  values (auth.uid(), 'unstop_challenge', 'challenge', p_challenge_id::text);
end;
$$;

grant execute on function public.fn_stop_challenge(uuid, text) to authenticated;
grant execute on function public.fn_unstop_challenge(uuid)     to authenticated;

-- ----- Blocked keywords ---------------------------------------------

create or replace function public.fn_block_keyword(p_keyword text, p_reason text default null)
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

  insert into public.admin_logs (admin_id, action, target_type, target_id, reason)
  values (auth.uid(), 'block_keyword', 'keyword', v_keyword, p_reason);
end;
$$;

create or replace function public.fn_unblock_keyword(p_keyword text)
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
  delete from public.blocked_keywords where lower(keyword) = v_keyword;

  insert into public.admin_logs (admin_id, action, target_type, target_id)
  values (auth.uid(), 'unblock_keyword', 'keyword', v_keyword);
end;
$$;

grant execute on function public.fn_block_keyword(text, text) to authenticated;
grant execute on function public.fn_unblock_keyword(text)     to authenticated;

-- ----- Post deletion (admin-side cleanup) ----------------------------

create or replace function public.fn_admin_delete_post(p_post_id uuid, p_reason text default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public._require_admin();

  delete from public.posts where id = p_post_id;

  insert into public.admin_logs (admin_id, action, target_type, target_id, reason)
  values (auth.uid(), 'delete_post', 'post', p_post_id::text, p_reason);
end;
$$;

grant execute on function public.fn_admin_delete_post(uuid, text) to authenticated;
