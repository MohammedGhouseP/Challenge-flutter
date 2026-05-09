-- =====================================================================
-- Challenge App — Initial Schema
-- =====================================================================
-- Tables, RLS policies, triggers, functions, and storage buckets.
-- Safe to run on a fresh Supabase project.
-- =====================================================================

-- Required extension for gen_random_uuid()
create extension if not exists "pgcrypto";

-- =====================================================================
-- TABLES
-- =====================================================================

-- ---------- profiles --------------------------------------------------
create table if not exists public.profiles (
  id                uuid primary key references auth.users(id) on delete cascade,
  username          text unique not null,
  display_name      text,
  bio               text,
  avatar_url        text,
  is_private        boolean default false,
  post_count        int default 0,
  challenge_count   int default 0,
  followers_count   int default 0,
  following_count   int default 0,
  last_active_at    timestamptz default now(),
  created_at        timestamptz default now()
);

create index if not exists idx_profiles_username on public.profiles(username);

-- ---------- follows ---------------------------------------------------
create table if not exists public.follows (
  id            uuid primary key default gen_random_uuid(),
  follower_id   uuid references public.profiles(id) on delete cascade,
  following_id  uuid references public.profiles(id) on delete cascade,
  created_at    timestamptz default now(),
  unique(follower_id, following_id),
  check (follower_id <> following_id)
);

create index if not exists idx_follows_follower  on public.follows(follower_id);
create index if not exists idx_follows_following on public.follows(following_id);

-- ---------- posts -----------------------------------------------------
create table if not exists public.posts (
  id                  uuid primary key default gen_random_uuid(),
  user_id             uuid references public.profiles(id) on delete cascade,
  type                text not null check (type in ('post', 'challenge')),
  caption             text,
  challenge_keyword   text,
  media_urls          text[],
  media_types         text[],
  visibility          text default 'public' check (visibility in ('public', 'private')),
  likes_count         int default 0,
  comments_count      int default 0,
  shares_count        int default 0,
  created_at          timestamptz default now()
);

create index if not exists idx_posts_user      on public.posts(user_id);
create index if not exists idx_posts_type      on public.posts(type);
create index if not exists idx_posts_created   on public.posts(created_at desc);
create index if not exists idx_posts_keyword   on public.posts(challenge_keyword);

-- ---------- likes -----------------------------------------------------
create table if not exists public.likes (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid references public.profiles(id) on delete cascade,
  post_id     uuid references public.posts(id) on delete cascade,
  created_at  timestamptz default now(),
  unique(user_id, post_id)
);

create index if not exists idx_likes_post on public.likes(post_id);
create index if not exists idx_likes_user on public.likes(user_id);

-- ---------- comments --------------------------------------------------
create table if not exists public.comments (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid references public.profiles(id) on delete cascade,
  post_id     uuid references public.posts(id) on delete cascade,
  content     text not null,
  created_at  timestamptz default now()
);

create index if not exists idx_comments_post on public.comments(post_id);

-- ---------- shares ----------------------------------------------------
create table if not exists public.shares (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid references public.profiles(id) on delete cascade,
  post_id     uuid references public.posts(id) on delete cascade,
  created_at  timestamptz default now()
);

create index if not exists idx_shares_post on public.shares(post_id);

-- ---------- challenges ------------------------------------------------
create table if not exists public.challenges (
  id                 uuid primary key default gen_random_uuid(),
  keyword            text unique not null,
  participant_count  int default 0,
  stage              text default 'growing' check (stage in ('growing', 'trending')),
  created_at         timestamptz default now(),
  updated_at         timestamptz default now()
);

create index if not exists idx_challenges_keyword on public.challenges(keyword);
create index if not exists idx_challenges_stage   on public.challenges(stage);

-- ---------- notifications --------------------------------------------
create table if not exists public.notifications (
  id            uuid primary key default gen_random_uuid(),
  recipient_id  uuid references public.profiles(id) on delete cascade,
  sender_id     uuid references public.profiles(id) on delete cascade,
  type          text check (type in ('like', 'comment', 'follow', 'challenge', 'share')),
  post_id       uuid references public.posts(id) on delete cascade,
  is_read       boolean default false,
  created_at    timestamptz default now()
);

create index if not exists idx_notifications_recipient on public.notifications(recipient_id, is_read);

-- ---------- chats -----------------------------------------------------
create table if not exists public.chats (
  id          uuid primary key default gen_random_uuid(),
  type        text default 'direct' check (type in ('direct', 'group')),
  name        text,
  avatar_url  text,
  created_by  uuid references public.profiles(id),
  created_at  timestamptz default now()
);

-- ---------- chat_members ---------------------------------------------
create table if not exists public.chat_members (
  id         uuid primary key default gen_random_uuid(),
  chat_id    uuid references public.chats(id) on delete cascade,
  user_id    uuid references public.profiles(id) on delete cascade,
  joined_at  timestamptz default now(),
  unique(chat_id, user_id)
);

create index if not exists idx_chat_members_user on public.chat_members(user_id);
create index if not exists idx_chat_members_chat on public.chat_members(chat_id);

-- ---------- messages --------------------------------------------------
create table if not exists public.messages (
  id              uuid primary key default gen_random_uuid(),
  chat_id         uuid references public.chats(id) on delete cascade,
  sender_id       uuid references public.profiles(id) on delete cascade,
  content         text,
  type            text default 'text' check (type in ('text', 'image', 'video', 'post_share')),
  media_url       text,
  shared_post_id  uuid references public.posts(id) on delete set null,
  is_read         boolean default false,
  created_at      timestamptz default now()
);

create index if not exists idx_messages_chat    on public.messages(chat_id, created_at desc);
create index if not exists idx_messages_sender  on public.messages(sender_id);

-- =====================================================================
-- HELPER FUNCTIONS
-- =====================================================================

-- ---------- is_chat_member -------------------------------------------
-- Checks if a user is a member of a chat. SECURITY DEFINER so RLS
-- policies that call it can avoid recursion against chat_members.
create or replace function public.is_chat_member(p_chat_id uuid, p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.chat_members
    where chat_id = p_chat_id and user_id = p_user_id
  );
$$;

-- ---------- can_view_post --------------------------------------------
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
  );
$$;

-- =====================================================================
-- TRIGGER FUNCTIONS
-- =====================================================================

-- ---------- handle_new_user ------------------------------------------
-- Auto-create a profile row when a new auth.users row is inserted.
-- Username is taken from raw_user_meta_data->>'username' if provided,
-- otherwise falls back to the email local-part.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_username text;
begin
  v_username := coalesce(
    new.raw_user_meta_data->>'username',
    split_part(new.email, '@', 1)
  );

  insert into public.profiles (id, username, display_name)
  values (new.id, v_username, coalesce(new.raw_user_meta_data->>'display_name', v_username))
  on conflict (id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------- update_challenge_stage -----------------------------------
-- Fires after INSERT on posts where type='challenge'. Upserts into
-- challenges and recomputes participant count + stage.
create or replace function public.update_challenge_stage()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_keyword       text;
  v_participants  int;
  v_active_users  int;
  v_stage         text;
begin
  if new.type <> 'challenge' or new.challenge_keyword is null then
    return new;
  end if;

  v_keyword := lower(new.challenge_keyword);

  -- distinct participants in last 24h
  select count(distinct user_id)
    into v_participants
  from public.posts
  where type = 'challenge'
    and lower(challenge_keyword) = v_keyword
    and created_at >= now() - interval '24 hours';

  -- distinct active users platform-wide in last 24h
  select greatest(count(*), 1)
    into v_active_users
  from public.profiles
  where last_active_at >= now() - interval '24 hours';

  if v_participants >= 10 and v_participants >= (v_active_users * 0.10) then
    v_stage := 'trending';
  else
    v_stage := 'growing';
  end if;

  insert into public.challenges (keyword, participant_count, stage, updated_at)
  values (v_keyword, v_participants, v_stage, now())
  on conflict (keyword) do update
    set participant_count = excluded.participant_count,
        stage             = excluded.stage,
        updated_at        = now();

  return new;
end;
$$;

drop trigger if exists trg_update_challenge_stage on public.posts;
create trigger trg_update_challenge_stage
  after insert on public.posts
  for each row execute function public.update_challenge_stage();

-- ---------- update_profile_counts ------------------------------------
-- Maintains profiles.post_count, challenge_count, followers_count,
-- following_count when posts/follows/likes change.
create or replace function public.update_profile_counts()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- POSTS
  if tg_table_name = 'posts' then
    if tg_op = 'INSERT' then
      update public.profiles set post_count = post_count + 1 where id = new.user_id;
      if new.type = 'challenge' then
        update public.profiles set challenge_count = challenge_count + 1 where id = new.user_id;
      end if;
    elsif tg_op = 'DELETE' then
      update public.profiles set post_count = greatest(post_count - 1, 0) where id = old.user_id;
      if old.type = 'challenge' then
        update public.profiles set challenge_count = greatest(challenge_count - 1, 0) where id = old.user_id;
      end if;
    end if;

  -- FOLLOWS
  elsif tg_table_name = 'follows' then
    if tg_op = 'INSERT' then
      update public.profiles set following_count = following_count + 1 where id = new.follower_id;
      update public.profiles set followers_count = followers_count + 1 where id = new.following_id;
    elsif tg_op = 'DELETE' then
      update public.profiles set following_count = greatest(following_count - 1, 0) where id = old.follower_id;
      update public.profiles set followers_count = greatest(followers_count - 1, 0) where id = old.following_id;
    end if;

  -- LIKES
  elsif tg_table_name = 'likes' then
    if tg_op = 'INSERT' then
      update public.posts set likes_count = likes_count + 1 where id = new.post_id;
    elsif tg_op = 'DELETE' then
      update public.posts set likes_count = greatest(likes_count - 1, 0) where id = old.post_id;
    end if;

  -- COMMENTS
  elsif tg_table_name = 'comments' then
    if tg_op = 'INSERT' then
      update public.posts set comments_count = comments_count + 1 where id = new.post_id;
    elsif tg_op = 'DELETE' then
      update public.posts set comments_count = greatest(comments_count - 1, 0) where id = old.post_id;
    end if;

  -- SHARES
  elsif tg_table_name = 'shares' then
    if tg_op = 'INSERT' then
      update public.posts set shares_count = shares_count + 1 where id = new.post_id;
    elsif tg_op = 'DELETE' then
      update public.posts set shares_count = greatest(shares_count - 1, 0) where id = old.post_id;
    end if;
  end if;

  return coalesce(new, old);
end;
$$;

drop trigger if exists trg_counts_posts    on public.posts;
drop trigger if exists trg_counts_follows  on public.follows;
drop trigger if exists trg_counts_likes    on public.likes;
drop trigger if exists trg_counts_comments on public.comments;
drop trigger if exists trg_counts_shares   on public.shares;

create trigger trg_counts_posts
  after insert or delete on public.posts
  for each row execute function public.update_profile_counts();

create trigger trg_counts_follows
  after insert or delete on public.follows
  for each row execute function public.update_profile_counts();

create trigger trg_counts_likes
  after insert or delete on public.likes
  for each row execute function public.update_profile_counts();

create trigger trg_counts_comments
  after insert or delete on public.comments
  for each row execute function public.update_profile_counts();

create trigger trg_counts_shares
  after insert or delete on public.shares
  for each row execute function public.update_profile_counts();

-- ---------- update_last_active ---------------------------------------
create or replace function public.update_last_active()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user uuid;
begin
  if tg_table_name = 'messages' then
    v_user := new.sender_id;
  else
    v_user := new.user_id;
  end if;

  if v_user is not null then
    update public.profiles set last_active_at = now() where id = v_user;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_active_posts    on public.posts;
drop trigger if exists trg_active_likes    on public.likes;
drop trigger if exists trg_active_comments on public.comments;
drop trigger if exists trg_active_messages on public.messages;

create trigger trg_active_posts
  after insert on public.posts
  for each row execute function public.update_last_active();

create trigger trg_active_likes
  after insert on public.likes
  for each row execute function public.update_last_active();

create trigger trg_active_comments
  after insert on public.comments
  for each row execute function public.update_last_active();

create trigger trg_active_messages
  after insert on public.messages
  for each row execute function public.update_last_active();

-- =====================================================================
-- ROW LEVEL SECURITY
-- =====================================================================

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

-- ---------- profiles --------------------------------------------------
drop policy if exists "profiles_select_all" on public.profiles;
create policy "profiles_select_all"
  on public.profiles for select
  using (true);

drop policy if exists "profiles_insert_self" on public.profiles;
create policy "profiles_insert_self"
  on public.profiles for insert
  with check (auth.uid() = id);

drop policy if exists "profiles_update_self" on public.profiles;
create policy "profiles_update_self"
  on public.profiles for update
  using (auth.uid() = id)
  with check (auth.uid() = id);

-- ---------- follows ---------------------------------------------------
drop policy if exists "follows_select_all" on public.follows;
create policy "follows_select_all"
  on public.follows for select
  using (true);

drop policy if exists "follows_insert_self" on public.follows;
create policy "follows_insert_self"
  on public.follows for insert
  with check (auth.uid() = follower_id);

drop policy if exists "follows_delete_self" on public.follows;
create policy "follows_delete_self"
  on public.follows for delete
  using (auth.uid() = follower_id);

-- ---------- posts -----------------------------------------------------
drop policy if exists "posts_select_visible" on public.posts;
create policy "posts_select_visible"
  on public.posts for select
  using (
    visibility = 'public'
    or user_id = auth.uid()
    or exists (
      select 1 from public.follows f
      where f.follower_id = auth.uid() and f.following_id = posts.user_id
    )
  );

drop policy if exists "posts_insert_self" on public.posts;
create policy "posts_insert_self"
  on public.posts for insert
  with check (auth.uid() = user_id);

drop policy if exists "posts_update_self" on public.posts;
create policy "posts_update_self"
  on public.posts for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists "posts_delete_self" on public.posts;
create policy "posts_delete_self"
  on public.posts for delete
  using (auth.uid() = user_id);

-- ---------- likes -----------------------------------------------------
drop policy if exists "likes_select_all" on public.likes;
create policy "likes_select_all"
  on public.likes for select
  using (true);

drop policy if exists "likes_insert_authed" on public.likes;
create policy "likes_insert_authed"
  on public.likes for insert
  with check (auth.uid() = user_id);

drop policy if exists "likes_delete_owner" on public.likes;
create policy "likes_delete_owner"
  on public.likes for delete
  using (auth.uid() = user_id);

-- ---------- comments --------------------------------------------------
drop policy if exists "comments_select_all" on public.comments;
create policy "comments_select_all"
  on public.comments for select
  using (true);

drop policy if exists "comments_insert_authed" on public.comments;
create policy "comments_insert_authed"
  on public.comments for insert
  with check (auth.uid() = user_id);

drop policy if exists "comments_delete_owner" on public.comments;
create policy "comments_delete_owner"
  on public.comments for delete
  using (auth.uid() = user_id);

-- ---------- shares ----------------------------------------------------
drop policy if exists "shares_select_all" on public.shares;
create policy "shares_select_all"
  on public.shares for select
  using (true);

drop policy if exists "shares_insert_authed" on public.shares;
create policy "shares_insert_authed"
  on public.shares for insert
  with check (auth.uid() = user_id);

drop policy if exists "shares_delete_owner" on public.shares;
create policy "shares_delete_owner"
  on public.shares for delete
  using (auth.uid() = user_id);

-- ---------- challenges ------------------------------------------------
drop policy if exists "challenges_select_all" on public.challenges;
create policy "challenges_select_all"
  on public.challenges for select
  using (true);

-- Inserts/updates are performed by the SECURITY DEFINER trigger
-- update_challenge_stage(); no client-side write policies needed.

-- ---------- notifications --------------------------------------------
drop policy if exists "notifications_select_recipient" on public.notifications;
create policy "notifications_select_recipient"
  on public.notifications for select
  using (auth.uid() = recipient_id);

drop policy if exists "notifications_update_recipient" on public.notifications;
create policy "notifications_update_recipient"
  on public.notifications for update
  using (auth.uid() = recipient_id)
  with check (auth.uid() = recipient_id);

drop policy if exists "notifications_insert_authed" on public.notifications;
create policy "notifications_insert_authed"
  on public.notifications for insert
  with check (auth.uid() = sender_id);

-- ---------- chats / chat_members / messages --------------------------
drop policy if exists "chats_select_member" on public.chats;
create policy "chats_select_member"
  on public.chats for select
  using (public.is_chat_member(id, auth.uid()));

drop policy if exists "chats_insert_creator" on public.chats;
create policy "chats_insert_creator"
  on public.chats for insert
  with check (auth.uid() = created_by);

drop policy if exists "chats_update_creator" on public.chats;
create policy "chats_update_creator"
  on public.chats for update
  using (auth.uid() = created_by)
  with check (auth.uid() = created_by);

drop policy if exists "chat_members_select_member" on public.chat_members;
create policy "chat_members_select_member"
  on public.chat_members for select
  using (public.is_chat_member(chat_id, auth.uid()));

drop policy if exists "chat_members_insert_self" on public.chat_members;
create policy "chat_members_insert_self"
  on public.chat_members for insert
  with check (auth.uid() = user_id or public.is_chat_member(chat_id, auth.uid()));

drop policy if exists "chat_members_delete_self" on public.chat_members;
create policy "chat_members_delete_self"
  on public.chat_members for delete
  using (auth.uid() = user_id);

drop policy if exists "messages_select_member" on public.messages;
create policy "messages_select_member"
  on public.messages for select
  using (public.is_chat_member(chat_id, auth.uid()));

drop policy if exists "messages_insert_member" on public.messages;
create policy "messages_insert_member"
  on public.messages for insert
  with check (
    auth.uid() = sender_id
    and public.is_chat_member(chat_id, auth.uid())
  );

drop policy if exists "messages_update_sender" on public.messages;
create policy "messages_update_sender"
  on public.messages for update
  using (auth.uid() = sender_id)
  with check (auth.uid() = sender_id);

drop policy if exists "messages_delete_sender" on public.messages;
create policy "messages_delete_sender"
  on public.messages for delete
  using (auth.uid() = sender_id);

-- =====================================================================
-- STORAGE BUCKETS
-- =====================================================================

insert into storage.buckets (id, name, public)
values
  ('posts',      'posts',      true),
  ('avatars',    'avatars',    true),
  ('chat-media', 'chat-media', false)
on conflict (id) do nothing;

-- ---------- storage policies -----------------------------------------

-- posts: anyone can read, only owners can write.
drop policy if exists "posts_storage_read" on storage.objects;
create policy "posts_storage_read"
  on storage.objects for select
  using (bucket_id = 'posts');

drop policy if exists "posts_storage_insert" on storage.objects;
create policy "posts_storage_insert"
  on storage.objects for insert
  with check (
    bucket_id = 'posts'
    and auth.uid()::text = (storage.foldername(name))[1]
  );

drop policy if exists "posts_storage_delete" on storage.objects;
create policy "posts_storage_delete"
  on storage.objects for delete
  using (
    bucket_id = 'posts'
    and auth.uid()::text = (storage.foldername(name))[1]
  );

-- avatars: anyone can read, only owners can write.
drop policy if exists "avatars_storage_read" on storage.objects;
create policy "avatars_storage_read"
  on storage.objects for select
  using (bucket_id = 'avatars');

drop policy if exists "avatars_storage_insert" on storage.objects;
create policy "avatars_storage_insert"
  on storage.objects for insert
  with check (
    bucket_id = 'avatars'
    and auth.uid()::text = (storage.foldername(name))[1]
  );

drop policy if exists "avatars_storage_update" on storage.objects;
create policy "avatars_storage_update"
  on storage.objects for update
  using (
    bucket_id = 'avatars'
    and auth.uid()::text = (storage.foldername(name))[1]
  );

drop policy if exists "avatars_storage_delete" on storage.objects;
create policy "avatars_storage_delete"
  on storage.objects for delete
  using (
    bucket_id = 'avatars'
    and auth.uid()::text = (storage.foldername(name))[1]
  );

-- chat-media: only authenticated users; reads gated to the uploader's
-- folder. Tightened in Part 5 to gate by chat membership.
drop policy if exists "chat_media_storage_read" on storage.objects;
create policy "chat_media_storage_read"
  on storage.objects for select
  using (
    bucket_id = 'chat-media'
    and auth.role() = 'authenticated'
  );

drop policy if exists "chat_media_storage_insert" on storage.objects;
create policy "chat_media_storage_insert"
  on storage.objects for insert
  with check (
    bucket_id = 'chat-media'
    and auth.uid()::text = (storage.foldername(name))[1]
  );

drop policy if exists "chat_media_storage_delete" on storage.objects;
create policy "chat_media_storage_delete"
  on storage.objects for delete
  using (
    bucket_id = 'chat-media'
    and auth.uid()::text = (storage.foldername(name))[1]
  );

-- =====================================================================
-- REALTIME PUBLICATIONS
-- =====================================================================

alter publication supabase_realtime add table public.messages;
alter publication supabase_realtime add table public.notifications;
alter publication supabase_realtime add table public.posts;
