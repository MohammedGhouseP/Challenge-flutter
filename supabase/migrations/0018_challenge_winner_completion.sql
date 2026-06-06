-- =====================================================================
-- Part 20 - Challenge winner declaration and lifecycle completion
-- =====================================================================
-- Persists winners/rankings, automates active -> voting -> completed, and
-- adds challenge-aware notifications for lifecycle events.
-- =====================================================================

alter table public.challenge_definitions
  add column if not exists winner_submission_id uuid;

alter table public.challenge_definitions
  add column if not exists completed_at timestamptz;

alter table public.challenge_submissions
  add column if not exists final_rank int;

do $$
begin
  if not exists (
    select 1
      from pg_constraint
     where conname = 'challenge_definitions_winner_submission_id_fkey'
       and conrelid = 'public.challenge_definitions'::regclass
  ) then
    alter table public.challenge_definitions
      add constraint challenge_definitions_winner_submission_id_fkey
      foreign key (winner_submission_id)
      references public.challenge_submissions(id)
      on delete set null;
  end if;
end $$;

create index if not exists idx_challenge_definitions_completed_recent
  on public.challenge_definitions(status, completed_at desc)
  where completed_at is not null;

create index if not exists idx_challenge_definitions_lifecycle
  on public.challenge_definitions(status, ends_at);

create index if not exists idx_challenge_submissions_rank
  on public.challenge_submissions(challenge_id, final_rank)
  where final_rank is not null;

alter table public.challenge_submissions
  drop constraint if exists challenge_submissions_final_rank_check;

alter table public.challenge_submissions
  add constraint challenge_submissions_final_rank_check
  check (final_rank is null or final_rank > 0);

alter table public.notifications
  add column if not exists challenge_id uuid
    references public.challenge_definitions(id) on delete cascade;

alter table public.notifications
  add column if not exists challenge_title text;

alter table public.notifications
  drop constraint if exists notifications_type_check;

alter table public.notifications
  add constraint notifications_type_check
  check (
    type in (
      'like',
      'comment',
      'follow',
      'challenge',
      'share',
      'challenge_winner',
      'challenge_voting_started',
      'challenge_ending_soon'
    )
  );

create index if not exists idx_notifications_challenge_id
  on public.notifications(challenge_id);

create index if not exists idx_notifications_challenge_recipient_type
  on public.notifications(recipient_id, challenge_id, type);

create or replace function public.guard_challenge_status_transitions()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.status = 'voting'
      and old.status <> 'voting'
      and coalesce(current_setting('app.opening_challenge_voting', true), '') <> 'true' then
    raise exception 'Open voting through fn_open_challenge_voting';
  end if;

  if new.status = 'completed'
      and old.status <> 'completed'
      and coalesce(current_setting('app.completing_challenge', true), '') <> 'true' then
    raise exception 'Complete challenges through fn_complete_challenge';
  end if;

  if (
    new.winner_submission_id is distinct from old.winner_submission_id
    or new.completed_at is distinct from old.completed_at
  ) and coalesce(current_setting('app.completing_challenge', true), '') <> 'true' then
    raise exception 'Set challenge winners through fn_complete_challenge';
  end if;

  return new;
end;
$$;

revoke execute on function public.guard_challenge_status_transitions()
  from public, anon, authenticated;

drop trigger if exists guard_challenge_completed_status_before_update
  on public.challenge_definitions;
drop trigger if exists guard_challenge_status_transitions_before_update
  on public.challenge_definitions;

create trigger guard_challenge_status_transitions_before_update
  before update of status, winner_submission_id, completed_at
  on public.challenge_definitions
  for each row execute function public.guard_challenge_status_transitions();

create or replace function public.fn_rank_challenge_submissions(
  p_challenge_id uuid
)
returns void
language sql
security definer
set search_path = public
as $$
  update public.challenge_submissions
     set final_rank = null
   where challenge_id = p_challenge_id;

  with ranked as (
    select id,
           row_number() over (
             order by vote_count desc, submitted_at asc, id asc
           )::int as rank
      from public.challenge_submissions
     where challenge_id = p_challenge_id
       and status = 'accepted'
  )
  update public.challenge_submissions s
     set final_rank = ranked.rank
    from ranked
   where s.id = ranked.id;
$$;

revoke execute on function public.fn_rank_challenge_submissions(uuid)
  from public, anon, authenticated;

create or replace function public.fn_notify_challenge_participants(
  p_challenge_id uuid,
  p_type text
)
returns void
language sql
security definer
set search_path = public
as $$
  insert into public.notifications (
    recipient_id,
    sender_id,
    type,
    challenge_id,
    challenge_title
  )
  select p.user_id,
         d.creator_id,
         p_type,
         d.id,
         d.title
    from public.challenge_definitions d
    join public.challenge_participants p
      on p.challenge_id = d.id
   where d.id = p_challenge_id
     and p.status <> 'withdrew'
     and not exists (
       select 1
         from public.notifications n
        where n.recipient_id = p.user_id
          and n.challenge_id = d.id
          and n.type = p_type
     );
$$;

revoke execute on function public.fn_notify_challenge_participants(uuid, text)
  from public, anon, authenticated;

create or replace function public.fn_mark_challenge_voting(
  p_challenge_id uuid
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform set_config('app.opening_challenge_voting', 'true', true);

  update public.challenge_definitions
     set status = 'voting'
   where id = p_challenge_id
     and status = 'active';

  perform public.fn_notify_challenge_participants(
    p_challenge_id,
    'challenge_voting_started'
  );
end;
$$;

revoke execute on function public.fn_mark_challenge_voting(uuid)
  from public, anon, authenticated;

create or replace function public.fn_mark_challenge_completed(
  p_challenge_id uuid,
  p_winner_submission_id uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_challenge public.challenge_definitions%rowtype;
  v_winner_submission_id uuid;
  v_winner_participant_id uuid;
  v_winner_user_id uuid;
begin
  select *
    into v_challenge
    from public.challenge_definitions
   where id = p_challenge_id
   for update;

  if not found then
    raise exception 'Challenge not found';
  end if;

  if v_challenge.status = 'completed' then
    return v_challenge.winner_submission_id;
  end if;

  if v_challenge.status <> 'voting' then
    raise exception 'Only voting challenges can be completed';
  end if;

  if p_winner_submission_id is not null then
    select id, participant_id, user_id
      into v_winner_submission_id, v_winner_participant_id, v_winner_user_id
      from public.challenge_submissions
     where id = p_winner_submission_id
       and challenge_id = p_challenge_id
       and status = 'accepted';

    if not found then
      raise exception 'Winner must be an accepted submission for this challenge';
    end if;
  else
    select id, participant_id, user_id
      into v_winner_submission_id, v_winner_participant_id, v_winner_user_id
      from public.challenge_submissions
     where challenge_id = p_challenge_id
       and status = 'accepted'
     order by vote_count desc, submitted_at asc, id asc
     limit 1;
  end if;

  perform public.fn_rank_challenge_submissions(p_challenge_id);

  if v_winner_participant_id is not null then
    update public.challenge_participants
       set status = case
         when id = v_winner_participant_id then 'winner'
         when status = 'winner' then 'submitted'
         else status
       end
     where challenge_id = p_challenge_id;
  end if;

  perform set_config('app.completing_challenge', 'true', true);

  update public.challenge_definitions
     set status = 'completed',
         winner_submission_id = v_winner_submission_id,
         completed_at = now()
   where id = p_challenge_id;

  if v_winner_user_id is not null then
    insert into public.notifications (
      recipient_id,
      sender_id,
      type,
      challenge_id,
      challenge_title
    )
    select v_winner_user_id,
           v_challenge.creator_id,
           'challenge_winner',
           v_challenge.id,
           v_challenge.title
     where not exists (
       select 1
         from public.notifications n
        where n.recipient_id = v_winner_user_id
          and n.challenge_id = v_challenge.id
          and n.type = 'challenge_winner'
     );
  end if;

  return v_winner_submission_id;
end;
$$;

revoke execute on function public.fn_mark_challenge_completed(uuid, uuid)
  from public, anon, authenticated;

create or replace function public.fn_open_challenge_voting(
  p_challenge_id uuid
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_actor uuid := auth.uid();
  v_is_admin boolean := false;
  v_challenge public.challenge_definitions%rowtype;
begin
  if v_actor is null then
    raise exception 'Not signed in';
  end if;

  select coalesce(is_admin, false)
    into v_is_admin
    from public.profiles
   where id = v_actor;

  select *
    into v_challenge
    from public.challenge_definitions
   where id = p_challenge_id
   for update;

  if not found then
    raise exception 'Challenge not found';
  end if;

  if v_challenge.creator_id <> v_actor and not coalesce(v_is_admin, false) then
    raise exception 'Only the creator can open voting';
  end if;

  if v_challenge.status <> 'active' then
    raise exception 'Only active challenges can move to voting';
  end if;

  if now() < v_challenge.ends_at then
    raise exception 'Voting opens after the challenge ends';
  end if;

  perform public.fn_mark_challenge_voting(p_challenge_id);
end;
$$;

grant execute on function public.fn_open_challenge_voting(uuid)
  to authenticated;

create or replace function public.fn_complete_challenge(
  p_challenge_id uuid,
  p_winner_submission_id uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_actor uuid := auth.uid();
  v_is_admin boolean := false;
  v_challenge public.challenge_definitions%rowtype;
begin
  if v_actor is null then
    raise exception 'Not signed in';
  end if;

  select coalesce(is_admin, false)
    into v_is_admin
    from public.profiles
   where id = v_actor;

  select *
    into v_challenge
    from public.challenge_definitions
   where id = p_challenge_id
   for update;

  if not found then
    raise exception 'Challenge not found';
  end if;

  if v_challenge.creator_id <> v_actor and not coalesce(v_is_admin, false) then
    raise exception 'Only the creator can complete this challenge';
  end if;

  if v_challenge.status = 'stopped' then
    raise exception 'Stopped challenges cannot be completed';
  end if;

  if v_challenge.status = 'draft' then
    raise exception 'Launch the challenge before completing it';
  end if;

  return public.fn_mark_challenge_completed(
    p_challenge_id,
    p_winner_submission_id
  );
end;
$$;

grant execute on function public.fn_complete_challenge(uuid, uuid)
  to authenticated;

create or replace function public.creator_select_winner(
  challenge_id uuid,
  submission_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_actor uuid := auth.uid();
  v_challenge public.challenge_definitions%rowtype;
begin
  if v_actor is null then
    raise exception 'Not signed in';
  end if;

  select *
   into v_challenge
    from public.challenge_definitions
   where id = creator_select_winner.challenge_id
   for update;

  if not found then
    raise exception 'Challenge not found';
  end if;

  if v_challenge.creator_id <> v_actor then
    raise exception 'Only the challenge creator can select a winner';
  end if;

  if v_challenge.status <> 'voting' then
    raise exception 'Winner can only be selected during voting';
  end if;

  return public.fn_mark_challenge_completed(
    creator_select_winner.challenge_id,
    creator_select_winner.submission_id
  );
end;
$$;

grant execute on function public.creator_select_winner(uuid, uuid)
  to authenticated;

create or replace function public.fn_refresh_challenge_lifecycle()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_challenge_id uuid;
begin
  for v_challenge_id in
    select id
      from public.challenge_definitions d
     where d.status = 'active'
       and d.ends_at > now()
       and d.ends_at <= now() + interval '24 hours'
  loop
    perform public.fn_notify_challenge_participants(
      v_challenge_id,
      'challenge_ending_soon'
    );
  end loop;

  for v_challenge_id in
    select id
      from public.challenge_definitions
     where status = 'active'
       and ends_at < now()
  loop
    perform public.fn_mark_challenge_voting(v_challenge_id);
  end loop;

  for v_challenge_id in
    select id
      from public.challenge_definitions
     where status = 'voting'
       and ends_at < now() - interval '24 hours'
  loop
    perform public.fn_mark_challenge_completed(v_challenge_id, null);
  end loop;
end;
$$;

revoke execute on function public.fn_refresh_challenge_lifecycle()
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
       where jobname = 'refresh_challenge_lifecycle_15m';

      perform cron.schedule(
        'refresh_challenge_lifecycle_15m',
        '*/15 * * * *',
        $job$select public.fn_refresh_challenge_lifecycle();$job$
      );
    exception
      when others then
        raise notice 'pg_cron job could not be scheduled: %', sqlerrm;
    end;
  else
    raise notice 'pg_cron is unavailable; schedule fn_refresh_challenge_lifecycle manually.';
  end if;
exception
  when undefined_function or undefined_table then
    raise notice 'pg_cron schema is unavailable; schedule fn_refresh_challenge_lifecycle manually.';
end $$;
