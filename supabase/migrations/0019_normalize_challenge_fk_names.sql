-- =====================================================================
-- Part 21 - Normalize structured challenge FK names for PostgREST hints
-- =====================================================================
-- Diagnostic query for live DBs:
--
-- select
--   con.conname,
--   con.conrelid::regclass as source_table,
--   src_att.attname as source_column,
--   con.confrelid::regclass as target_table,
--   dst_att.attname as target_column
-- from pg_constraint con
-- join unnest(con.conkey) with ordinality src_cols(attnum, ord) on true
-- join unnest(con.confkey) with ordinality dst_cols(attnum, ord)
--   on dst_cols.ord = src_cols.ord
-- join pg_attribute src_att
--   on src_att.attrelid = con.conrelid
--  and src_att.attnum = src_cols.attnum
-- join pg_attribute dst_att
--   on dst_att.attrelid = con.confrelid
--  and dst_att.attnum = dst_cols.attnum
-- where con.contype = 'f'
--   and con.conrelid in (
--     'public.challenge_definitions'::regclass,
--     'public.challenge_participants'::regclass,
--     'public.challenge_submissions'::regclass,
--     'public.challenge_votes'::regclass
--   )
-- order by source_table::text, con.conname, src_cols.ord;
--
-- The app uses these names in PostgREST !constraint hints so
-- challenge_definitions <-> challenge_submissions embeds are unambiguous.
-- =====================================================================

do $$
declare
  v_constraint text;
begin
  select con.conname
    into v_constraint
    from pg_constraint con
    join pg_attribute src_att
      on src_att.attrelid = con.conrelid
     and src_att.attnum = con.conkey[1]
   where con.contype = 'f'
     and con.conrelid = 'public.challenge_participants'::regclass
     and con.confrelid = 'public.challenge_definitions'::regclass
     and src_att.attname = 'challenge_id'
   limit 1;

  if v_constraint is not null
      and v_constraint <> 'challenge_participants_challenge_id_fkey'
      and not exists (
        select 1 from pg_constraint
         where conrelid = 'public.challenge_participants'::regclass
           and conname = 'challenge_participants_challenge_id_fkey'
      ) then
    execute format(
      'alter table public.challenge_participants rename constraint %I to challenge_participants_challenge_id_fkey',
      v_constraint
    );
  end if;

  select con.conname
    into v_constraint
    from pg_constraint con
    join pg_attribute src_att
      on src_att.attrelid = con.conrelid
     and src_att.attnum = con.conkey[1]
   where con.contype = 'f'
     and con.conrelid = 'public.challenge_submissions'::regclass
     and con.confrelid = 'public.challenge_definitions'::regclass
     and src_att.attname = 'challenge_id'
   limit 1;

  if v_constraint is not null
      and v_constraint <> 'challenge_submissions_challenge_id_fkey'
      and not exists (
        select 1 from pg_constraint
         where conrelid = 'public.challenge_submissions'::regclass
           and conname = 'challenge_submissions_challenge_id_fkey'
      ) then
    execute format(
      'alter table public.challenge_submissions rename constraint %I to challenge_submissions_challenge_id_fkey',
      v_constraint
    );
  end if;

  select con.conname
    into v_constraint
    from pg_constraint con
    join pg_attribute src_att
      on src_att.attrelid = con.conrelid
     and src_att.attnum = con.conkey[1]
   where con.contype = 'f'
     and con.conrelid = 'public.challenge_submissions'::regclass
     and con.confrelid = 'public.challenge_participants'::regclass
     and src_att.attname = 'participant_id'
   limit 1;

  if v_constraint is not null
      and v_constraint <> 'challenge_submissions_participant_id_fkey'
      and not exists (
        select 1 from pg_constraint
         where conrelid = 'public.challenge_submissions'::regclass
           and conname = 'challenge_submissions_participant_id_fkey'
      ) then
    execute format(
      'alter table public.challenge_submissions rename constraint %I to challenge_submissions_participant_id_fkey',
      v_constraint
    );
  end if;

  select con.conname
    into v_constraint
    from pg_constraint con
    join pg_attribute src_att
      on src_att.attrelid = con.conrelid
     and src_att.attnum = con.conkey[1]
   where con.contype = 'f'
     and con.conrelid = 'public.challenge_votes'::regclass
     and con.confrelid = 'public.challenge_submissions'::regclass
     and src_att.attname = 'submission_id'
   limit 1;

  if v_constraint is not null
      and v_constraint <> 'challenge_votes_submission_id_fkey'
      and not exists (
        select 1 from pg_constraint
         where conrelid = 'public.challenge_votes'::regclass
           and conname = 'challenge_votes_submission_id_fkey'
      ) then
    execute format(
      'alter table public.challenge_votes rename constraint %I to challenge_votes_submission_id_fkey',
      v_constraint
    );
  end if;

  select con.conname
    into v_constraint
    from pg_constraint con
    join pg_attribute src_att
      on src_att.attrelid = con.conrelid
     and src_att.attnum = con.conkey[1]
   where con.contype = 'f'
     and con.conrelid = 'public.challenge_definitions'::regclass
     and con.confrelid = 'public.challenge_submissions'::regclass
     and src_att.attname = 'winner_submission_id'
   limit 1;

  if v_constraint is not null
      and v_constraint <> 'challenge_definitions_winner_submission_id_fkey'
      and not exists (
        select 1 from pg_constraint
         where conrelid = 'public.challenge_definitions'::regclass
           and conname = 'challenge_definitions_winner_submission_id_fkey'
      ) then
    execute format(
      'alter table public.challenge_definitions rename constraint %I to challenge_definitions_winner_submission_id_fkey',
      v_constraint
    );
  end if;
end $$;
