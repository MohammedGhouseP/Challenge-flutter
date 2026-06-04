-- =====================================================================
-- Part 14 - Structured challenges
-- =====================================================================
-- Additive structured challenge system. The existing hashtag-oriented
-- public.challenges table remains untouched for legacy posts.
-- =====================================================================

do $$
begin
  create type public.challenge_proof_type as enum ('photo', 'video', 'text', 'any');
exception when duplicate_object then null;
end $$;

do $$
begin
  create type public.challenge_definition_status as enum (
    'draft', 'active', 'voting', 'completed', 'stopped'
  );
exception when duplicate_object then null;
end $$;

do $$
begin
  create type public.challenge_participant_status as enum (
    'joined', 'submitted', 'withdrew', 'winner'
  );
exception when duplicate_object then null;
end $$;

do $$
begin
  create type public.challenge_submission_status as enum (
    'pending', 'accepted', 'rejected'
  );
exception when duplicate_object then null;
end $$;

do $$
begin
  create type public.challenge_call_status as enum (
    'pending', 'accepted', 'declined', 'expired'
  );
exception when duplicate_object then null;
end $$;

create table if not exists public.challenge_definitions (
  id                 uuid primary key default gen_random_uuid(),
  creator_id         uuid not null references public.profiles(id) on delete cascade,
  title              text not null,
  description        text,
  rules_text         text,
  proof_type         public.challenge_proof_type not null default 'any',
  category           text,
  cover_url          text,
  starts_at          timestamptz not null,
  ends_at            timestamptz not null,
  hashtag            text not null unique,
  status             public.challenge_definition_status not null default 'draft',
  max_participants   int,
  prize_description  text,
  created_at         timestamptz not null default now(),
  constraint challenge_definitions_title_length_check
    check (length(trim(title)) between 3 and 120),
  constraint challenge_definitions_description_length_check
    check (description is null or length(description) <= 2200),
  constraint challenge_definitions_rules_length_check
    check (rules_text is null or length(rules_text) <= 5000),
  constraint challenge_definitions_category_length_check
    check (category is null or length(category) <= 60),
  constraint challenge_definitions_hashtag_check
    check (hashtag = lower(hashtag) and hashtag ~ '^[a-z0-9_]{3,60}$'),
  constraint challenge_definitions_date_range_check
    check (ends_at > starts_at),
  constraint challenge_definitions_max_participants_check
    check (max_participants is null or max_participants > 0),
  constraint challenge_definitions_prize_length_check
    check (prize_description is null or length(prize_description) <= 500)
);

create table if not exists public.challenge_participants (
  id            uuid primary key default gen_random_uuid(),
  challenge_id  uuid not null references public.challenge_definitions(id) on delete cascade,
  user_id       uuid not null references public.profiles(id) on delete cascade,
  joined_at     timestamptz not null default now(),
  status        public.challenge_participant_status not null default 'joined',
  unique (challenge_id, user_id)
);

create table if not exists public.challenge_submissions (
  id              uuid primary key default gen_random_uuid(),
  challenge_id    uuid not null references public.challenge_definitions(id) on delete cascade,
  participant_id  uuid not null references public.challenge_participants(id) on delete cascade,
  user_id         uuid not null references public.profiles(id) on delete cascade,
  media_urls      text[] not null default '{}',
  caption         text,
  submitted_at    timestamptz not null default now(),
  vote_count      int not null default 0,
  status          public.challenge_submission_status not null default 'pending',
  constraint challenge_submissions_caption_length_check
    check (caption is null or length(caption) <= 2200),
  constraint challenge_submissions_media_count_check
    check (cardinality(media_urls) <= 10),
  constraint challenge_submissions_vote_count_check
    check (vote_count >= 0),
  unique (challenge_id, user_id)
);

create table if not exists public.challenge_votes (
  id             uuid primary key default gen_random_uuid(),
  submission_id  uuid not null references public.challenge_submissions(id) on delete cascade,
  voter_id       uuid not null references public.profiles(id) on delete cascade,
  created_at     timestamptz not null default now(),
  unique (submission_id, voter_id)
);

create table if not exists public.challenge_calls (
  id            uuid primary key default gen_random_uuid(),
  from_user     uuid not null references public.profiles(id) on delete cascade,
  to_user       uuid not null references public.profiles(id) on delete cascade,
  challenge_id  uuid not null references public.challenge_definitions(id) on delete cascade,
  message       text,
  status        public.challenge_call_status not null default 'pending',
  expires_at    timestamptz not null,
  created_at    timestamptz not null default now(),
  constraint challenge_calls_different_users_check
    check (from_user <> to_user),
  constraint challenge_calls_message_length_check
    check (message is null or length(message) <= 500),
  constraint challenge_calls_expiry_check
    check (expires_at > created_at),
  unique (from_user, challenge_id, to_user)
);

-- Foreign keys are not indexed automatically by Postgres. These indexes
-- cover joins, RLS checks, cascades, and the common challenge detail reads.
create index if not exists idx_challenge_definitions_creator
  on public.challenge_definitions(creator_id);
create index if not exists idx_challenge_definitions_status_ends
  on public.challenge_definitions(status, ends_at);
create unique index if not exists idx_challenge_definitions_hashtag_lower
  on public.challenge_definitions(lower(hashtag));

create index if not exists idx_challenge_participants_challenge
  on public.challenge_participants(challenge_id, joined_at);
create index if not exists idx_challenge_participants_user
  on public.challenge_participants(user_id);

create index if not exists idx_challenge_submissions_challenge
  on public.challenge_submissions(challenge_id, status, submitted_at desc);
create index if not exists idx_challenge_submissions_participant
  on public.challenge_submissions(participant_id);
create index if not exists idx_challenge_submissions_user
  on public.challenge_submissions(user_id);

create index if not exists idx_challenge_votes_submission
  on public.challenge_votes(submission_id);
create index if not exists idx_challenge_votes_voter
  on public.challenge_votes(voter_id);

create index if not exists idx_challenge_calls_from
  on public.challenge_calls(from_user, created_at desc);
create index if not exists idx_challenge_calls_to
  on public.challenge_calls(to_user, created_at desc);
create index if not exists idx_challenge_calls_challenge
  on public.challenge_calls(challenge_id);

-- ---------------------------------------------------------------------
-- Lifecycle guards
-- ---------------------------------------------------------------------

create or replace function public.prepare_challenge_definition_insert()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  new.creator_id := auth.uid();
  new.title := trim(new.title);
  new.hashtag := lower(trim(both '_' from regexp_replace(
    regexp_replace(new.hashtag, '^#', ''),
    '[^a-zA-Z0-9]+', '_', 'g'
  )));
  new.status := 'draft';
  return new;
end;
$$;

revoke execute on function public.prepare_challenge_definition_insert()
  from public, anon, authenticated;

drop trigger if exists prepare_challenge_definition_before_insert
  on public.challenge_definitions;
create trigger prepare_challenge_definition_before_insert
  before insert on public.challenge_definitions
  for each row execute function public.prepare_challenge_definition_insert();

create or replace function public.prepare_challenge_participant_insert()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_challenge public.challenge_definitions%rowtype;
  v_count int;
begin
  new.user_id := auth.uid();
  new.status := 'joined';
  new.joined_at := now();

  select * into v_challenge
  from public.challenge_definitions
  where id = new.challenge_id
  for update;

  if not found or v_challenge.status <> 'active' then
    raise exception 'Challenge is not accepting participants';
  end if;
  if now() < v_challenge.starts_at or now() >= v_challenge.ends_at then
    raise exception 'Challenge is outside its join window';
  end if;

  if v_challenge.max_participants is not null then
    select count(*) into v_count
    from public.challenge_participants
    where challenge_id = new.challenge_id
      and status <> 'withdrew';
    if v_count >= v_challenge.max_participants then
      raise exception 'Challenge is full';
    end if;
  end if;

  return new;
end;
$$;

revoke execute on function public.prepare_challenge_participant_insert()
  from public, anon, authenticated;

drop trigger if exists prepare_challenge_participant_before_insert
  on public.challenge_participants;
create trigger prepare_challenge_participant_before_insert
  before insert on public.challenge_participants
  for each row execute function public.prepare_challenge_participant_insert();

create or replace function public.prepare_challenge_submission_insert()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_participant public.challenge_participants%rowtype;
  v_proof_type public.challenge_proof_type;
begin
  new.user_id := auth.uid();
  new.vote_count := 0;
  new.status := 'pending';
  new.submitted_at := now();
  new.caption := nullif(trim(new.caption), '');

  select * into v_participant
  from public.challenge_participants
  where id = new.participant_id
    and challenge_id = new.challenge_id
    and user_id = auth.uid();

  if not found or v_participant.status not in ('joined', 'submitted') then
    raise exception 'Join this challenge before submitting proof';
  end if;

  select proof_type into v_proof_type
  from public.challenge_definitions
  where id = new.challenge_id
    and status = 'active'
    and now() >= starts_at
    and now() < ends_at;

  if not found then
    raise exception 'Challenge is not accepting submissions';
  end if;
  if v_proof_type = 'text' and new.caption is null then
    raise exception 'Text proof requires a caption';
  end if;
  if v_proof_type in ('photo', 'video') and cardinality(new.media_urls) = 0 then
    raise exception 'Media proof requires an upload';
  end if;
  if v_proof_type = 'any'
      and cardinality(new.media_urls) = 0
      and new.caption is null then
    raise exception 'Add proof before submitting';
  end if;

  update public.challenge_participants
     set status = 'submitted'
   where id = new.participant_id;
  return new;
end;
$$;

revoke execute on function public.prepare_challenge_submission_insert()
  from public, anon, authenticated;

drop trigger if exists prepare_challenge_submission_before_insert
  on public.challenge_submissions;
create trigger prepare_challenge_submission_before_insert
  before insert on public.challenge_submissions
  for each row execute function public.prepare_challenge_submission_insert();

create or replace function public.prepare_challenge_vote_insert()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  new.voter_id := auth.uid();
  new.created_at := now();

  if not exists (
    select 1
    from public.challenge_submissions s
    join public.challenge_definitions d on d.id = s.challenge_id
    where s.id = new.submission_id
      and s.status = 'accepted'
      and d.status = 'voting'
  ) then
    raise exception 'Voting is not open for this submission';
  end if;
  return new;
end;
$$;

revoke execute on function public.prepare_challenge_vote_insert()
  from public, anon, authenticated;

drop trigger if exists prepare_challenge_vote_before_insert
  on public.challenge_votes;
create trigger prepare_challenge_vote_before_insert
  before insert on public.challenge_votes
  for each row execute function public.prepare_challenge_vote_insert();

create or replace function public.update_challenge_submission_vote_count()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'INSERT' then
    update public.challenge_submissions
       set vote_count = vote_count + 1
     where id = new.submission_id;
    return new;
  end if;

  update public.challenge_submissions
     set vote_count = greatest(vote_count - 1, 0)
   where id = old.submission_id;
  return old;
end;
$$;

revoke execute on function public.update_challenge_submission_vote_count()
  from public, anon, authenticated;

drop trigger if exists update_challenge_vote_count
  on public.challenge_votes;
create trigger update_challenge_vote_count
  after insert or delete on public.challenge_votes
  for each row execute function public.update_challenge_submission_vote_count();

create or replace function public.prepare_challenge_call_insert()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  new.from_user := auth.uid();
  new.status := 'pending';
  new.created_at := now();
  new.expires_at := coalesce(new.expires_at, now() + interval '7 days');
  new.message := nullif(trim(new.message), '');

  if new.to_user = auth.uid() then
    raise exception 'You cannot call yourself to a challenge';
  end if;
  if not exists (
    select 1 from public.challenge_definitions
    where id = new.challenge_id and status = 'active'
  ) then
    raise exception 'Challenge is not active';
  end if;
  return new;
end;
$$;

revoke execute on function public.prepare_challenge_call_insert()
  from public, anon, authenticated;

drop trigger if exists prepare_challenge_call_before_insert
  on public.challenge_calls;
create trigger prepare_challenge_call_before_insert
  before insert on public.challenge_calls
  for each row execute function public.prepare_challenge_call_insert();

create or replace function public.guard_challenge_call_update()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if old.to_user <> auth.uid() then
    raise exception 'Only the recipient can respond to this challenge call';
  end if;
  if old.status <> 'pending' or old.expires_at <= now() then
    raise exception 'Challenge call is no longer pending';
  end if;
  if new.status not in ('accepted', 'declined') then
    raise exception 'Choose accepted or declined';
  end if;

  new.id := old.id;
  new.from_user := old.from_user;
  new.to_user := old.to_user;
  new.challenge_id := old.challenge_id;
  new.message := old.message;
  new.expires_at := old.expires_at;
  new.created_at := old.created_at;
  return new;
end;
$$;

revoke execute on function public.guard_challenge_call_update()
  from public, anon, authenticated;

drop trigger if exists guard_challenge_call_before_update
  on public.challenge_calls;
create trigger guard_challenge_call_before_update
  before update on public.challenge_calls
  for each row execute function public.guard_challenge_call_update();

create or replace function public.fn_respond_challenge_call(
  p_call_id uuid,
  p_status public.challenge_call_status
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_call public.challenge_calls%rowtype;
begin
  if p_status not in ('accepted', 'declined') then
    raise exception 'Choose accepted or declined';
  end if;

  select * into v_call
  from public.challenge_calls
  where id = p_call_id
    and to_user = auth.uid()
  for update;

  if not found then
    raise exception 'Challenge call not found';
  end if;

  update public.challenge_calls
     set status = p_status
   where id = p_call_id;

  if p_status = 'accepted' then
    insert into public.challenge_participants (challenge_id, user_id)
    values (v_call.challenge_id, auth.uid())
    on conflict (challenge_id, user_id) do nothing;
  end if;
end;
$$;

grant execute on function public.fn_respond_challenge_call(
  uuid, public.challenge_call_status
) to authenticated;

-- Challenge creators can review pending proof without receiving direct
-- table UPDATE access that could mutate user IDs or vote counters.
create or replace function public.fn_review_challenge_submission(
  p_submission_id uuid,
  p_status public.challenge_submission_status
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if p_status not in ('accepted', 'rejected') then
    raise exception 'Choose accepted or rejected';
  end if;

  update public.challenge_submissions s
     set status = p_status
    from public.challenge_definitions d
   where s.id = p_submission_id
     and d.id = s.challenge_id
     and d.creator_id = auth.uid();

  if not found then
    raise exception 'Submission not found or not owned by your challenge';
  end if;
end;
$$;

grant execute on function public.fn_review_challenge_submission(
  uuid, public.challenge_submission_status
) to authenticated;

-- ---------------------------------------------------------------------
-- RLS
-- ---------------------------------------------------------------------

alter table public.challenge_definitions enable row level security;
alter table public.challenge_participants enable row level security;
alter table public.challenge_submissions enable row level security;
alter table public.challenge_votes enable row level security;
alter table public.challenge_calls enable row level security;

drop policy if exists "challenge_definitions_select_visible"
  on public.challenge_definitions;
create policy "challenge_definitions_select_visible"
  on public.challenge_definitions for select
  using (
    status = 'active'
    or status = 'voting'
    or status = 'completed'
    or creator_id = (select auth.uid())
  );

drop policy if exists "challenge_definitions_insert_creator"
  on public.challenge_definitions;
create policy "challenge_definitions_insert_creator"
  on public.challenge_definitions for insert
  to authenticated
  with check (creator_id = (select auth.uid()));

drop policy if exists "challenge_definitions_update_creator"
  on public.challenge_definitions;
create policy "challenge_definitions_update_creator"
  on public.challenge_definitions for update
  to authenticated
  using (creator_id = (select auth.uid()))
  with check (creator_id = (select auth.uid()));

drop policy if exists "challenge_definitions_delete_creator"
  on public.challenge_definitions;
create policy "challenge_definitions_delete_creator"
  on public.challenge_definitions for delete
  to authenticated
  using (creator_id = (select auth.uid()));

drop policy if exists "challenge_participants_select_all"
  on public.challenge_participants;
create policy "challenge_participants_select_all"
  on public.challenge_participants for select
  using (true);

drop policy if exists "challenge_participants_insert_self"
  on public.challenge_participants;
create policy "challenge_participants_insert_self"
  on public.challenge_participants for insert
  to authenticated
  with check (user_id = (select auth.uid()));

drop policy if exists "challenge_submissions_select_visible"
  on public.challenge_submissions;
create policy "challenge_submissions_select_visible"
  on public.challenge_submissions for select
  using (
    status = 'accepted'
    or user_id = (select auth.uid())
    or exists (
      select 1
      from public.challenge_definitions d
      where d.id = challenge_id
        and d.creator_id = (select auth.uid())
    )
  );

drop policy if exists "challenge_submissions_insert_self"
  on public.challenge_submissions;
create policy "challenge_submissions_insert_self"
  on public.challenge_submissions for insert
  to authenticated
  with check (user_id = (select auth.uid()));

drop policy if exists "challenge_votes_select_all"
  on public.challenge_votes;
create policy "challenge_votes_select_all"
  on public.challenge_votes for select
  using (true);

drop policy if exists "challenge_votes_insert_self"
  on public.challenge_votes;
create policy "challenge_votes_insert_self"
  on public.challenge_votes for insert
  to authenticated
  with check (voter_id = (select auth.uid()));

drop policy if exists "challenge_calls_select_party"
  on public.challenge_calls;
create policy "challenge_calls_select_party"
  on public.challenge_calls for select
  to authenticated
  using (
    from_user = (select auth.uid())
    or to_user = (select auth.uid())
  );

drop policy if exists "challenge_calls_insert_sender"
  on public.challenge_calls;
create policy "challenge_calls_insert_sender"
  on public.challenge_calls for insert
  to authenticated
  with check (from_user = (select auth.uid()));

drop policy if exists "challenge_calls_update_recipient"
  on public.challenge_calls;
create policy "challenge_calls_update_recipient"
  on public.challenge_calls for update
  to authenticated
  using (to_user = (select auth.uid()))
  with check (to_user = (select auth.uid()));

-- Realtime keeps participant avatars, submissions, votes, and calls fresh.
do $$
begin
  begin
    alter publication supabase_realtime add table public.challenge_definitions;
  exception when duplicate_object then null;
  end;
  begin
    alter publication supabase_realtime add table public.challenge_participants;
  exception when duplicate_object then null;
  end;
  begin
    alter publication supabase_realtime add table public.challenge_submissions;
  exception when duplicate_object then null;
  end;
  begin
    alter publication supabase_realtime add table public.challenge_votes;
  exception when duplicate_object then null;
  end;
  begin
    alter publication supabase_realtime add table public.challenge_calls;
  exception when duplicate_object then null;
  end;
end $$;
