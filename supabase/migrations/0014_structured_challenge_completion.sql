-- =====================================================================
-- Part 16 - Structured challenge completion
-- =====================================================================
-- Lets a challenge creator end voting and mark a deterministic winner.
-- The client calls this RPC instead of updating participant/challenge rows
-- directly, so ownership and accepted-submission checks stay server-side.
-- =====================================================================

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

  perform set_config('app.opening_challenge_voting', 'true', true);

  update public.challenge_definitions
     set status = 'voting'
   where id = p_challenge_id;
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
  v_winner_submission_id uuid;
  v_winner_participant_id uuid;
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

  if v_challenge.status = 'completed' then
    raise exception 'Challenge is already completed';
  end if;

  if v_challenge.status = 'stopped' then
    raise exception 'Stopped challenges cannot be completed';
  end if;

  if v_challenge.status = 'draft' then
    raise exception 'Launch the challenge before completing it';
  end if;

  if v_challenge.status <> 'voting' then
    raise exception 'Open voting before completing this challenge';
  end if;

  if now() < v_challenge.starts_at then
    raise exception 'Challenge has not started yet';
  end if;

  if p_winner_submission_id is not null then
    select id, participant_id
      into v_winner_submission_id, v_winner_participant_id
      from public.challenge_submissions
     where id = p_winner_submission_id
       and challenge_id = p_challenge_id
       and status = 'accepted';

    if not found then
      raise exception 'Winner must be an accepted submission for this challenge';
    end if;
  else
    select id, participant_id
      into v_winner_submission_id, v_winner_participant_id
      from public.challenge_submissions
     where challenge_id = p_challenge_id
       and status = 'accepted'
     order by vote_count desc, submitted_at asc, id asc
     limit 1;
  end if;

  if v_winner_participant_id is not null then
    update public.challenge_participants
       set status = 'winner'
     where id = v_winner_participant_id;
  end if;

  perform set_config('app.completing_challenge', 'true', true);

  update public.challenge_definitions
     set status = 'completed'
   where id = p_challenge_id;

  return v_winner_submission_id;
end;
$$;

grant execute on function public.fn_complete_challenge(uuid, uuid)
  to authenticated;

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
  before update of status on public.challenge_definitions
  for each row execute function public.guard_challenge_status_transitions();
