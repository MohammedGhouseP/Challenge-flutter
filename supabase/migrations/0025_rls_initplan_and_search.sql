-- =====================================================================
-- Part 28 - Perf: wrap auth.uid() in RLS policies + bidirectional search
-- =====================================================================
-- Fix (perf): the linter `auth_rls_initplan` flags policies that call
-- auth.uid() directly, which Postgres re-evaluates per row. Wrapping it as
-- (select auth.uid()) lets the planner evaluate it once (initplan).
--
-- This DO block rewrites every policy on the affected tables, preserving
-- the exact USING / WITH CHECK logic and only wrapping the uid call. It is
-- idempotent: already-wrapped occurrences (in either display form) are
-- protected first, so re-running changes nothing.
-- =====================================================================

do $$
declare
  r record;
  v_qual text;
  v_check text;
  v_sql text;
begin
  for r in
    select tablename, policyname, qual, with_check
      from pg_policies
     where schemaname = 'public'
       and tablename = any (array[
         'posts','profiles','messages','follows','likes','notifications',
         'shares','chats','chat_members','admin_logs','blocked_keywords'
       ])
       and (
         coalesce(qual, '')       like '%auth.uid()%'
         or coalesce(with_check,'') like '%auth.uid()%'
       )
  loop
    v_qual  := r.qual;
    v_check := r.with_check;

    if v_qual is not null then
      v_qual := regexp_replace(v_qual,
        '\(\s*select\s+auth\.uid\(\)(\s+as\s+uid)?\s*\)', '@@UID@@', 'gi');
      v_qual := replace(v_qual, 'auth.uid()', '(select auth.uid())');
      v_qual := replace(v_qual, '@@UID@@', '(select auth.uid())');
    end if;

    if v_check is not null then
      v_check := regexp_replace(v_check,
        '\(\s*select\s+auth\.uid\(\)(\s+as\s+uid)?\s*\)', '@@UID@@', 'gi');
      v_check := replace(v_check, 'auth.uid()', '(select auth.uid())');
      v_check := replace(v_check, '@@UID@@', '(select auth.uid())');
    end if;

    if v_qual is not null and v_check is not null then
      v_sql := format('alter policy %I on public.%I using (%s) with check (%s)',
                      r.policyname, r.tablename, v_qual, v_check);
    elsif v_qual is not null then
      v_sql := format('alter policy %I on public.%I using (%s)',
                      r.policyname, r.tablename, v_qual);
    else
      v_sql := format('alter policy %I on public.%I with check (%s)',
                      r.policyname, r.tablename, v_check);
    end if;

    execute v_sql;
  end loop;
end $$;

-- =====================================================================
-- Fix (security): user search excludes both directions of a block.
-- profiles RLS (0023) already hides users who blocked the viewer, but it
-- intentionally still shows users the viewer blocked (so the blocked-list
-- screen can render them to unblock). Search must additionally drop users
-- the viewer has blocked. security invoker keeps RLS in force.
-- =====================================================================

create or replace function public.search_users(
  p_query text,
  p_limit int default 20
)
returns setof public.profiles
language sql
stable
security invoker
set search_path = public
as $$
  select p.*
    from public.profiles p
   where (select auth.uid()) is not null
     and p.id <> (select auth.uid())
     and (
       p.username ilike '%' || p_query || '%'
       or p.display_name ilike '%' || p_query || '%'
     )
     and not exists (
       select 1
         from public.blocks b
        where (b.blocker_id = (select auth.uid()) and b.blocked_id = p.id)
           or (b.blocker_id = p.id and b.blocked_id = (select auth.uid()))
     )
   order by p.followers_count desc, p.created_at desc
   limit greatest(1, least(coalesce(p_limit, 20), 50));
$$;

revoke execute on function public.search_users(text, int) from public, anon;
grant execute on function public.search_users(text, int) to authenticated;
