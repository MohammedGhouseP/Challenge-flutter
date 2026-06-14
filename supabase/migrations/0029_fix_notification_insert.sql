-- =====================================================================
-- Part 31 - Security: validated notification inserts
-- =====================================================================
-- Direct authenticated INSERT on notifications allowed spoofed sender,
-- recipient, and type combinations. Revoke that path and expose narrow RPCs
-- that prove the triggering row/action exists for the caller.
-- =====================================================================

alter table public.notifications
  add column if not exists comment_id uuid
    references public.comments(id) on delete cascade;

create index if not exists idx_notifications_comment
  on public.notifications(comment_id);

revoke insert on public.notifications from anon, authenticated;

drop policy if exists "notifications_insert_authed"
  on public.notifications;

create or replace function public.insert_like_notification(
  p_recipient_id uuid,
  p_post_id uuid
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := (select auth.uid());
begin
  if v_uid is null then
    raise exception 'Not authenticated';
  end if;

  if not exists (
    select 1
      from public.likes
     where user_id = v_uid
       and post_id = p_post_id
  ) then
    raise exception 'Like does not exist';
  end if;

  insert into public.notifications(recipient_id, sender_id, type, post_id)
  values(p_recipient_id, v_uid, 'like', p_post_id)
  on conflict do nothing;
end;
$$;

create or replace function public.insert_comment_notification(
  p_recipient_id uuid,
  p_post_id uuid,
  p_comment_id uuid
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := (select auth.uid());
begin
  if v_uid is null then
    raise exception 'Not authenticated';
  end if;

  if not exists (
    select 1
      from public.comments
     where id = p_comment_id
       and user_id = v_uid
       and post_id = p_post_id
  ) then
    raise exception 'Comment does not exist';
  end if;

  insert into public.notifications(
    recipient_id,
    sender_id,
    type,
    post_id,
    comment_id
  )
  values(p_recipient_id, v_uid, 'comment', p_post_id, p_comment_id)
  on conflict do nothing;
end;
$$;

create or replace function public.insert_comment_reply_notification(
  p_recipient_id uuid,
  p_post_id uuid,
  p_comment_id uuid,
  p_parent_comment_id uuid
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := (select auth.uid());
begin
  if v_uid is null then
    raise exception 'Not authenticated';
  end if;

  if not exists (
    select 1
      from public.comments reply
      join public.comments parent
        on parent.id = reply.parent_comment_id
     where reply.id = p_comment_id
       and reply.user_id = v_uid
       and reply.post_id = p_post_id
       and reply.parent_comment_id = p_parent_comment_id
       and parent.user_id = p_recipient_id
  ) then
    raise exception 'Comment reply does not exist';
  end if;

  insert into public.notifications(
    recipient_id,
    sender_id,
    type,
    post_id,
    comment_id
  )
  values(p_recipient_id, v_uid, 'comment_reply', p_post_id, p_comment_id)
  on conflict do nothing;
end;
$$;

create or replace function public.insert_follow_notification(
  p_recipient_id uuid
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := (select auth.uid());
begin
  if v_uid is null then
    raise exception 'Not authenticated';
  end if;

  if not exists (
    select 1
      from public.follows
     where follower_id = v_uid
       and following_id = p_recipient_id
  ) then
    raise exception 'Follow does not exist';
  end if;

  insert into public.notifications(recipient_id, sender_id, type)
  values(p_recipient_id, v_uid, 'follow')
  on conflict do nothing;
end;
$$;

create or replace function public.insert_share_notification(
  p_recipient_id uuid,
  p_post_id uuid
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := (select auth.uid());
begin
  if v_uid is null then
    raise exception 'Not authenticated';
  end if;

  if not exists (
    select 1
      from public.shares
     where user_id = v_uid
       and post_id = p_post_id
  ) then
    raise exception 'Share does not exist';
  end if;

  insert into public.notifications(recipient_id, sender_id, type, post_id)
  values(p_recipient_id, v_uid, 'share', p_post_id)
  on conflict do nothing;
end;
$$;

create or replace function public.insert_post_tag_notification(
  p_recipient_id uuid,
  p_post_id uuid
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := (select auth.uid());
begin
  if v_uid is null then
    raise exception 'Not authenticated';
  end if;

  if not exists (
    select 1
      from public.posts p
      join public.post_tags pt
        on pt.post_id = p.id
     where p.id = p_post_id
       and p.user_id = v_uid
       and pt.tagged_user_id = p_recipient_id
  ) then
    raise exception 'Post tag does not exist';
  end if;

  insert into public.notifications(recipient_id, sender_id, type, post_id)
  values(p_recipient_id, v_uid, 'post_tag', p_post_id)
  on conflict do nothing;
end;
$$;

create or replace function public.insert_challenge_notification(
  p_recipient_id uuid,
  p_type text,
  p_challenge_id uuid
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := (select auth.uid());
begin
  if v_uid is null then
    raise exception 'Not authenticated';
  end if;

  if p_type not in (
    'challenge_call',
    'challenge_winner',
    'challenge_voting_started',
    'challenge_ending_soon'
  ) then
    raise exception 'Invalid notification type';
  end if;

  if p_type = 'challenge_call' and not exists (
    select 1
      from public.challenge_calls
     where from_user = v_uid
       and to_user = p_recipient_id
       and challenge_id = p_challenge_id
  ) then
    raise exception 'Challenge call does not exist';
  end if;

  if p_type = 'challenge_winner' and not exists (
    select 1
      from public.challenge_definitions d
      join public.challenge_submissions s
        on s.id = d.winner_submission_id
     where d.id = p_challenge_id
       and d.creator_id = v_uid
       and d.status = 'completed'
       and s.user_id = p_recipient_id
  ) then
    raise exception 'Challenge winner does not exist';
  end if;

  if p_type = 'challenge_voting_started' and not exists (
    select 1
      from public.challenge_definitions d
      join public.challenge_participants p
        on p.challenge_id = d.id
     where d.id = p_challenge_id
       and d.creator_id = v_uid
       and d.status = 'voting'
       and p.user_id = p_recipient_id
       and p.status <> 'withdrew'
  ) then
    raise exception 'Challenge voting action does not exist';
  end if;

  if p_type = 'challenge_ending_soon' and not exists (
    select 1
      from public.challenge_definitions d
      join public.challenge_participants p
        on p.challenge_id = d.id
     where d.id = p_challenge_id
       and d.creator_id = v_uid
       and d.status = 'active'
       and d.ends_at > now()
       and d.ends_at <= now() + interval '24 hours'
       and p.user_id = p_recipient_id
       and p.status <> 'withdrew'
  ) then
    raise exception 'Challenge ending action does not exist';
  end if;

  insert into public.notifications(
    recipient_id,
    sender_id,
    type,
    challenge_id
  )
  values(p_recipient_id, v_uid, p_type, p_challenge_id)
  on conflict do nothing;
end;
$$;

revoke execute on function public.insert_like_notification(uuid, uuid)
  from public, anon;
revoke execute on function public.insert_comment_notification(uuid, uuid, uuid)
  from public, anon;
revoke execute on function public.insert_comment_reply_notification(uuid, uuid, uuid, uuid)
  from public, anon;
revoke execute on function public.insert_follow_notification(uuid)
  from public, anon;
revoke execute on function public.insert_share_notification(uuid, uuid)
  from public, anon;
revoke execute on function public.insert_post_tag_notification(uuid, uuid)
  from public, anon;
revoke execute on function public.insert_challenge_notification(uuid, text, uuid)
  from public, anon;

grant execute on function public.insert_like_notification(uuid, uuid)
  to authenticated;
grant execute on function public.insert_comment_notification(uuid, uuid, uuid)
  to authenticated;
grant execute on function public.insert_comment_reply_notification(uuid, uuid, uuid, uuid)
  to authenticated;
grant execute on function public.insert_follow_notification(uuid)
  to authenticated;
grant execute on function public.insert_share_notification(uuid, uuid)
  to authenticated;
grant execute on function public.insert_post_tag_notification(uuid, uuid)
  to authenticated;
grant execute on function public.insert_challenge_notification(uuid, text, uuid)
  to authenticated;
