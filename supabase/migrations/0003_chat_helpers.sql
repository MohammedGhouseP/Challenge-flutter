-- =====================================================================
-- Part 5 — Chat helpers
-- =====================================================================

-- Soft-delete flag for messages. Existing rows default to false.
alter table public.messages
  add column if not exists is_deleted boolean not null default false;

-- =====================================================================
-- RPC: fetch the current user's chat list with the last-message preview,
-- unread count, and member rollups in a single round-trip.
-- =====================================================================

create or replace function public.fn_user_chat_list()
returns table (
  chat_id                  uuid,
  type                     text,
  name                     text,
  avatar_url               text,
  created_by               uuid,
  created_at               timestamptz,
  last_message_id          uuid,
  last_message_content     text,
  last_message_type        text,
  last_message_sender_id   uuid,
  last_message_is_deleted  boolean,
  last_message_created_at  timestamptz,
  unread_count             int,
  members                  jsonb
)
language sql
stable
security invoker
set search_path = public
as $$
  with my_chats as (
    select cm.chat_id from public.chat_members cm
    where cm.user_id = auth.uid()
  )
  select
    c.id,
    c.type,
    c.name,
    c.avatar_url,
    c.created_by,
    c.created_at,
    lm.id,
    lm.content,
    lm.type,
    lm.sender_id,
    lm.is_deleted,
    lm.created_at,
    coalesce(ur.count, 0)::int,
    coalesce(mb.list, '[]'::jsonb)
  from public.chats c
  inner join my_chats on my_chats.chat_id = c.id
  left join lateral (
    select m.id, m.content, m.type, m.sender_id, m.is_deleted, m.created_at
    from public.messages m
    where m.chat_id = c.id
    order by m.created_at desc
    limit 1
  ) lm on true
  left join lateral (
    select count(*)::int as count
    from public.messages m
    where m.chat_id = c.id
      and m.sender_id <> auth.uid()
      and not m.is_read
  ) ur on true
  left join lateral (
    select jsonb_agg(to_jsonb(p)) as list
    from public.chat_members cm
    join public.profiles p on p.id = cm.user_id
    where cm.chat_id = c.id
  ) mb on true
  order by coalesce(lm.created_at, c.created_at) desc;
$$;

grant execute on function public.fn_user_chat_list() to authenticated;

-- =====================================================================
-- RPC: total unread count across all the user's chats. Cheap to call.
-- =====================================================================

create or replace function public.fn_unread_message_count()
returns int
language sql
stable
security invoker
set search_path = public
as $$
  select coalesce(count(*), 0)::int
  from public.messages m
  join public.chat_members cm
    on cm.chat_id = m.chat_id and cm.user_id = auth.uid()
  where m.sender_id <> auth.uid() and not m.is_read;
$$;

grant execute on function public.fn_unread_message_count() to authenticated;

-- =====================================================================
-- RPC: find or create a direct chat between current user and other user
-- =====================================================================

create or replace function public.fn_find_or_create_direct_chat(p_other uuid)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_chat_id uuid;
begin
  if p_other = auth.uid() then
    raise exception 'Cannot chat with self';
  end if;

  select c.id into v_chat_id
  from public.chats c
  join public.chat_members m1 on m1.chat_id = c.id and m1.user_id = auth.uid()
  join public.chat_members m2 on m2.chat_id = c.id and m2.user_id = p_other
  where c.type = 'direct'
  limit 1;

  if v_chat_id is not null then
    return v_chat_id;
  end if;

  insert into public.chats (type, created_by) values ('direct', auth.uid())
  returning id into v_chat_id;
  insert into public.chat_members (chat_id, user_id) values
    (v_chat_id, auth.uid()),
    (v_chat_id, p_other);

  return v_chat_id;
end;
$$;

grant execute on function public.fn_find_or_create_direct_chat(uuid) to authenticated;
