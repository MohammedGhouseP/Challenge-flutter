-- =====================================================================
-- Part 24 - Polls, quote posts, profile enhancements, suggestions
-- =====================================================================

alter table public.posts
  add column if not exists poll_options jsonb;

alter table public.posts
  add column if not exists quoted_post_id uuid;

do $$
begin
  if not exists (
    select 1
      from pg_constraint
     where conname = 'posts_quoted_post_id_fkey'
       and conrelid = 'public.posts'::regclass
  ) then
    alter table public.posts
      add constraint posts_quoted_post_id_fkey
      foreign key (quoted_post_id)
      references public.posts(id)
      on delete set null;
  end if;
end $$;

alter table public.posts
  drop constraint if exists posts_poll_options_shape_check;

alter table public.posts
  add constraint posts_poll_options_shape_check
  check (
    poll_options is null
    or (
      jsonb_typeof(poll_options) = 'array'
      and jsonb_array_length(poll_options) between 2 and 4
    )
  );

alter table public.profiles
  add column if not exists website_url text;

alter table public.profiles
  add column if not exists total_challenge_wins int not null default 0;

alter table public.profiles
  drop constraint if exists profiles_total_challenge_wins_check;

alter table public.profiles
  add constraint profiles_total_challenge_wins_check
  check (total_challenge_wins >= 0);

-- discovery_score is created in 0016; this guard keeps environments that
-- predate it (or fresh shadow DBs) in sync. No-op where it already exists.
alter table public.challenge_definitions
  add column if not exists discovery_score double precision not null default 0;

create table if not exists public.poll_votes (
  id        uuid primary key default gen_random_uuid(),
  post_id   uuid not null references public.posts(id) on delete cascade,
  user_id   uuid not null references public.profiles(id) on delete cascade,
  option_id text not null,
  voted_at  timestamptz not null default now(),
  unique (post_id, user_id)
);

create index if not exists idx_poll_votes_post
  on public.poll_votes(post_id);

create index if not exists idx_posts_quoted_post
  on public.posts(quoted_post_id)
  where quoted_post_id is not null;

create index if not exists idx_profiles_suggested_users
  on public.profiles(followers_count desc, total_challenge_wins desc)
  where is_banned = false;

alter table public.poll_votes enable row level security;

drop policy if exists "poll_votes_select_visible" on public.poll_votes;
create policy "poll_votes_select_visible"
  on public.poll_votes for select
  using (user_id = (select auth.uid()));

drop policy if exists "poll_votes_insert_self" on public.poll_votes;

create or replace function public.vote_on_poll(
  p_post_id uuid,
  p_option_id text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := (select auth.uid());
  v_options jsonb;
  v_option_exists boolean;
  v_next jsonb;
begin
  if v_uid is null then
    raise exception 'Not signed in';
  end if;

  select poll_options
    into v_options
    from public.posts
   where id = p_post_id
   for update;

  if v_options is null then
    raise exception 'This post does not have a poll';
  end if;

  select exists (
    select 1
      from jsonb_array_elements(v_options) item
     where item->>'id' = p_option_id
  ) into v_option_exists;

  if not v_option_exists then
    raise exception 'Poll option not found';
  end if;

  insert into public.poll_votes (post_id, user_id, option_id)
  values (p_post_id, v_uid, p_option_id);

  select jsonb_agg(
           case
             when item->>'id' = p_option_id then
               jsonb_set(
                 item,
                 '{votes}',
                 to_jsonb(coalesce((item->>'votes')::int, 0) + 1),
                 true
               )
             else item
           end
           order by ord
         )
    into v_next
    from jsonb_array_elements(v_options) with ordinality as t(item, ord);

  update public.posts
     set poll_options = v_next
   where id = p_post_id;

  return v_next;
exception
  when unique_violation then
    raise exception 'You already voted on this poll';
end;
$$;

revoke execute on function public.vote_on_poll(uuid, text)
  from public, anon;
grant execute on function public.vote_on_poll(uuid, text) to authenticated;

create or replace function public.recompute_profile_challenge_wins(
  p_user_id uuid
)
returns void
language sql
security definer
set search_path = public
as $$
  update public.profiles p
     set total_challenge_wins = (
       select count(*)::int
         from public.challenge_definitions d
         join public.challenge_submissions s
           on s.id = d.winner_submission_id
        where s.user_id = p_user_id
     )
   where p.id = p_user_id;
$$;

revoke execute on function public.recompute_profile_challenge_wins(uuid)
  from public, anon, authenticated;

create or replace function public.sync_total_challenge_wins()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_old_user uuid;
  v_new_user uuid;
begin
  if old.winner_submission_id is not null then
    select user_id into v_old_user
      from public.challenge_submissions
     where id = old.winner_submission_id;
  end if;

  if new.winner_submission_id is not null then
    select user_id into v_new_user
      from public.challenge_submissions
     where id = new.winner_submission_id;
  end if;

  if v_old_user is not null then
    perform public.recompute_profile_challenge_wins(v_old_user);
  end if;

  if v_new_user is not null and v_new_user is distinct from v_old_user then
    perform public.recompute_profile_challenge_wins(v_new_user);
  end if;

  return new;
end;
$$;

revoke execute on function public.sync_total_challenge_wins()
  from public, anon, authenticated;

drop trigger if exists sync_total_challenge_wins_after_update
  on public.challenge_definitions;
create trigger sync_total_challenge_wins_after_update
  after update of winner_submission_id on public.challenge_definitions
  for each row
  when (new.winner_submission_id is distinct from old.winner_submission_id)
  execute function public.sync_total_challenge_wins();

create or replace function public.get_suggested_users(p_limit int default 10)
returns setof public.profiles
language sql
security definer
set search_path = public
as $$
  select p.*
    from public.profiles p
   where auth.uid() is not null
     and p.id <> auth.uid()
     and p.is_banned = false
     and not exists (
       select 1
         from public.follows f
        where f.follower_id = auth.uid()
          and f.following_id = p.id
     )
     and not exists (
       select 1
         from public.blocks b
        where (b.blocker_id = auth.uid() and b.blocked_id = p.id)
           or (b.blocker_id = p.id and b.blocked_id = auth.uid())
     )
   order by p.followers_count desc,
            (p.total_challenge_wins > 0) desc,
            p.total_challenge_wins desc,
            p.created_at desc
   limit greatest(1, least(coalesce(p_limit, 10), 50));
$$;

revoke execute on function public.get_suggested_users(int)
  from public, anon;
grant execute on function public.get_suggested_users(int) to authenticated;
