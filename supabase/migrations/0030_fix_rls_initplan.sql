-- =====================================================================
-- Part 32 - Performance: wrap remaining auth.uid() calls in RLS policies
-- =====================================================================
-- Catches policies missed by 0025, including storage.objects policies. The
-- rewrite is idempotent: already-wrapped auth.uid() calls are protected
-- before replacing the remaining bare calls.
-- =====================================================================

do $$
declare
  r record;
  v_qual text;
  v_check text;
  v_sql text;
begin
  for r in
    select schemaname, tablename, policyname, qual, with_check
      from pg_policies
     where schemaname in ('public', 'storage')
       and (
         coalesce(qual, '') like '%auth.uid()%'
         or coalesce(with_check, '') like '%auth.uid()%'
       )
  loop
    v_qual := r.qual;
    v_check := r.with_check;

    if v_qual is not null then
      v_qual := regexp_replace(
        v_qual,
        '\(\s*select\s+auth\.uid\(\)(\s+as\s+uid)?\s*\)',
        '@@UID@@',
        'gi'
      );
      v_qual := replace(v_qual, 'auth.uid()', '(select auth.uid())');
      v_qual := replace(v_qual, '@@UID@@', '(select auth.uid())');
    end if;

    if v_check is not null then
      v_check := regexp_replace(
        v_check,
        '\(\s*select\s+auth\.uid\(\)(\s+as\s+uid)?\s*\)',
        '@@UID@@',
        'gi'
      );
      v_check := replace(v_check, 'auth.uid()', '(select auth.uid())');
      v_check := replace(v_check, '@@UID@@', '(select auth.uid())');
    end if;

    if v_qual is not null and v_check is not null then
      v_sql := format(
        'alter policy %I on %I.%I using (%s) with check (%s)',
        r.policyname,
        r.schemaname,
        r.tablename,
        v_qual,
        v_check
      );
    elsif v_qual is not null then
      v_sql := format(
        'alter policy %I on %I.%I using (%s)',
        r.policyname,
        r.schemaname,
        r.tablename,
        v_qual
      );
    else
      v_sql := format(
        'alter policy %I on %I.%I with check (%s)',
        r.policyname,
        r.schemaname,
        r.tablename,
        v_check
      );
    end if;

    execute v_sql;
  end loop;
end $$;
