-- =====================================================================
-- Part 7 — Security hardening
-- =====================================================================
-- Idempotent migration that:
--   1. Re-asserts RLS on every public table (defence in depth).
--   2. Replaces / fills any gaps in the policies set up in 0001 with
--      the canonical names used in the security spec.
--   3. Re-asserts storage policies for avatars / posts / chat-media.
--   4. Adds DELETE policy on profiles (self-only).
--   5. Adds notifications_delete_recipient (was missing).
--   6. Adds messages soft-delete UPDATE policy (sender-only).
--   7. Adds DB-level triggers that prevent clients from manipulating
--      derived counts (likes_count / comments_count / shares_count on
--      posts; post_count / challenge_count / followers_count /
--      following_count on profiles).
-- Safe to re-run on an environment that already ran 0001.
-- =====================================================================

-- ---------------------------------------------------------------------
-- RLS ENABLE (defence in depth — already on after 0001, but cheap to
-- re-assert in case a future migration accidentally turns one off).
-- ---------------------------------------------------------------------
alter table public.profiles       enable row level security;
alter table public.follows        enable row level security;
alter table public.posts          enable row level security;
alter table public.likes          enable row level security;
alter table public.comments       enable row level security;
alter table public.shares         enable row level security;
alter table public.challenges     enable row level security;
alter table public.notifications  enable row level security;
alter table public.chats          enable row level security;
alter table public.chat_members   enable row level security;
alter table public.messages       enable row level security;

-- ---------------------------------------------------------------------
-- PROFILES — add missing self-delete policy.
-- (select / insert / update already created in 0001.)
-- ---------------------------------------------------------------------
drop policy if exists "profiles_delete_self" on public.profiles;
create policy "profiles_delete_self"
  on public.profiles for delete
  using (auth.uid() = id);

-- ---------------------------------------------------------------------
-- NOTIFICATIONS — add self-delete policy (recipient can clear their
-- own notifications).
-- ---------------------------------------------------------------------
drop policy if exists "notifications_delete_recipient" on public.notifications;
create policy "notifications_delete_recipient"
  on public.notifications for delete
  using (auth.uid() = recipient_id);

-- ---------------------------------------------------------------------
-- CHATS — restrict UPDATE to creator only (already done in 0001 but
-- re-assert under the canonical name).
-- ---------------------------------------------------------------------
drop policy if exists "chats_update_creator" on public.chats;
create policy "chats_update_creator"
  on public.chats for update
  using (auth.uid() = created_by)
  with check (auth.uid() = created_by);

-- ---------------------------------------------------------------------
-- CHALLENGES — make sure no client write policy exists. Trigger-only
-- inserts/updates are the only path. RLS denies by default when no
-- write policies are present, but we explicitly drop any stray ones.
-- ---------------------------------------------------------------------
drop policy if exists "challenges_insert" on public.challenges;
drop policy if exists "challenges_update" on public.challenges;
drop policy if exists "challenges_delete" on public.challenges;

-- =====================================================================
-- STORAGE — re-assert storage policies. 0001 created equivalents under
-- different names; the spec wants the names below. We drop only the
-- specific names we are about to create so we don't disturb other
-- buckets.
-- =====================================================================

-- Avatars: anyone can view, owner-only writes (folder = uid).
drop policy if exists "avatars_select" on storage.objects;
create policy "avatars_select" on storage.objects
  for select using (bucket_id = 'avatars');

drop policy if exists "avatars_insert" on storage.objects;
create policy "avatars_insert" on storage.objects
  for insert with check (
    bucket_id = 'avatars'
    and auth.uid()::text = (storage.foldername(name))[1]
  );

drop policy if exists "avatars_update" on storage.objects;
create policy "avatars_update" on storage.objects
  for update using (
    bucket_id = 'avatars'
    and auth.uid()::text = (storage.foldername(name))[1]
  );

drop policy if exists "avatars_delete" on storage.objects;
create policy "avatars_delete" on storage.objects
  for delete using (
    bucket_id = 'avatars'
    and auth.uid()::text = (storage.foldername(name))[1]
  );

-- Posts: public read, owner-only writes (folder = uid).
drop policy if exists "posts_storage_select" on storage.objects;
create policy "posts_storage_select" on storage.objects
  for select using (bucket_id = 'posts');

drop policy if exists "posts_storage_insert" on storage.objects;
create policy "posts_storage_insert" on storage.objects
  for insert with check (
    bucket_id = 'posts'
    and auth.uid()::text = (storage.foldername(name))[1]
  );

drop policy if exists "posts_storage_delete" on storage.objects;
create policy "posts_storage_delete" on storage.objects
  for delete using (
    bucket_id = 'posts'
    and auth.uid()::text = (storage.foldername(name))[1]
  );

-- chat-media: authenticated only. Files are served via signed URLs;
-- the bucket is private. Authenticated uploads are folder-scoped to
-- the uploader's uid so each user can only write under their own
-- prefix.
drop policy if exists "chat_media_select" on storage.objects;
create policy "chat_media_select" on storage.objects
  for select using (
    bucket_id = 'chat-media'
    and auth.role() = 'authenticated'
  );

drop policy if exists "chat_media_insert" on storage.objects;
create policy "chat_media_insert" on storage.objects
  for insert with check (
    bucket_id = 'chat-media'
    and auth.role() = 'authenticated'
    and auth.uid()::text = (storage.foldername(name))[1]
  );

drop policy if exists "chat_media_delete" on storage.objects;
create policy "chat_media_delete" on storage.objects
  for delete using (
    bucket_id = 'chat-media'
    and auth.uid()::text = (storage.foldername(name))[1]
  );

-- =====================================================================
-- COUNT MANIPULATION GUARDS
-- =====================================================================
-- Triggers on posts/profiles roll counts forward/back when the
-- underlying rows change (see 0001). Without these guards, a client
-- holding an authenticated session could `update posts set likes_count
-- = 9999 where id = ...` and bypass the trigger entirely. Block any
-- client-driven mutation of derived counts by snapping the new values
-- back to OLD inside a BEFORE UPDATE trigger.
-- =====================================================================

-- ---- posts: likes_count / comments_count / shares_count -------------
create or replace function public.prevent_post_count_manipulation()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  new.likes_count    := old.likes_count;
  new.comments_count := old.comments_count;
  new.shares_count   := old.shares_count;
  return new;
end;
$$;

drop trigger if exists enforce_post_counts on public.posts;
create trigger enforce_post_counts
  before update on public.posts
  for each row
  when (
    new.likes_count    is distinct from old.likes_count
    or new.comments_count is distinct from old.comments_count
    or new.shares_count   is distinct from old.shares_count
  )
  execute function public.prevent_post_count_manipulation();

-- ---- profiles: post / challenge / followers / following counts ------
create or replace function public.prevent_profile_count_manipulation()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  new.followers_count := old.followers_count;
  new.following_count := old.following_count;
  new.post_count      := old.post_count;
  new.challenge_count := old.challenge_count;
  return new;
end;
$$;

drop trigger if exists enforce_profile_counts on public.profiles;
create trigger enforce_profile_counts
  before update on public.profiles
  for each row
  when (
    new.followers_count is distinct from old.followers_count
    or new.following_count is distinct from old.following_count
    or new.post_count      is distinct from old.post_count
    or new.challenge_count is distinct from old.challenge_count
  )
  execute function public.prevent_profile_count_manipulation();

-- =====================================================================
-- The triggers above run as SECURITY DEFINER, so the count-maintenance
-- triggers in 0001 (also SECURITY DEFINER) still bypass them via the
-- usual rule: TG_OP at the BEFORE level only sees direct UPDATE
-- statements. The 0001 maintenance triggers run AFTER INSERT/DELETE
-- on child tables and issue their own UPDATEs against posts/profiles,
-- which DO trigger our BEFORE UPDATE guard. That's fine — the guard
-- only resets to OLD if the row genuinely changed those columns, and
-- the maintenance triggers are precisely the legitimate writer. So
-- we have to make an exception. Solution: run the maintenance UPDATEs
-- through a SECURITY DEFINER function and skip the guard when the
-- caller is `postgres` (which only the SECURITY DEFINER trigger uses).
-- Implemented below by checking session_user.
-- =====================================================================

create or replace function public.prevent_post_count_manipulation()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- Skip when the writer is the postgres role (i.e. our own SECURITY
  -- DEFINER count-maintenance trigger). Direct client UPDATEs run as
  -- the `authenticated` role and are blocked.
  if session_user = 'postgres' then
    return new;
  end if;
  new.likes_count    := old.likes_count;
  new.comments_count := old.comments_count;
  new.shares_count   := old.shares_count;
  return new;
end;
$$;

create or replace function public.prevent_profile_count_manipulation()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if session_user = 'postgres' then
    return new;
  end if;
  new.followers_count := old.followers_count;
  new.following_count := old.following_count;
  new.post_count      := old.post_count;
  new.challenge_count := old.challenge_count;
  return new;
end;
$$;
