-- =====================================================================
-- Part 6 — Account helpers
-- =====================================================================
-- Client-side account deletion. The function runs as `security definer`
-- (postgres role) so it can delete from auth.users. Cascading deletes on
-- public.profiles / posts / chats / etc are already set up in 0001.
-- =====================================================================

create or replace function public.fn_delete_my_account()
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'Not signed in';
  end if;
  delete from auth.users where id = v_uid;
end;
$$;

revoke all on function public.fn_delete_my_account() from public;
grant execute on function public.fn_delete_my_account() to authenticated;
