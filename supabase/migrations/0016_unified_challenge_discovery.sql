-- =====================================================================
-- Part 18 - Unified challenge discovery
-- =====================================================================
-- Links structured challenges to the legacy hashtag challenge system and
-- gives challenge_definitions a sortable discovery score.
-- =====================================================================

alter table public.challenge_definitions
  add column if not exists hashtag_keyword text;

alter table public.challenge_definitions
  add column if not exists discovery_score double precision not null default 0;

alter table public.challenge_definitions
  drop constraint if exists challenge_definitions_hashtag_keyword_check;

alter table public.challenge_definitions
  add constraint challenge_definitions_hashtag_keyword_check
  check (
    hashtag_keyword is null
    or (
      hashtag_keyword = lower(hashtag_keyword)
      and hashtag_keyword ~ '^[a-z0-9_]{3,60}$'
    )
  );

create unique index if not exists idx_challenge_definitions_hashtag_keyword_unique
  on public.challenge_definitions(hashtag_keyword)
  where hashtag_keyword is not null;

create index if not exists idx_challenge_definitions_discovery
  on public.challenge_definitions(status, discovery_score desc, ends_at);

update public.challenge_definitions
   set hashtag_keyword = hashtag
 where hashtag_keyword is null;

alter table public.posts
  add column if not exists challenge_definition_id uuid;

do $$
begin
  if not exists (
    select 1
      from pg_constraint
     where conname = 'posts_challenge_definition_id_fkey'
       and conrelid = 'public.posts'::regclass
  ) then
    alter table public.posts
      add constraint posts_challenge_definition_id_fkey
      foreign key (challenge_definition_id)
      references public.challenge_definitions(id)
      on delete set null;
  end if;
end $$;

create index if not exists idx_posts_challenge_definition
  on public.posts(challenge_definition_id);

create index if not exists idx_posts_challenge_keyword_created
  on public.posts(challenge_keyword, created_at desc)
  where challenge_keyword is not null;

create or replace function public.fn_challenge_discovery_score(
  p_challenge_id uuid
)
returns double precision
language sql
stable
security definer
set search_path = public
as $$
  with stats as (
    select d.id,
           count(distinct p.id) filter (
             where p.status <> 'withdrew'
           ) as participant_count,
           count(distinct s.id) as submission_count,
           least(
             1.0,
             greatest(
               0.0,
               1.0 - (
                 extract(epoch from (now() - d.created_at)) / 2592000.0
               )
             )
           ) as recency_decay
      from public.challenge_definitions d
      left join public.challenge_participants p
        on p.challenge_id = d.id
      left join public.challenge_submissions s
        on s.challenge_id = d.id
     where d.id = p_challenge_id
     group by d.id, d.created_at
  )
  select coalesce(
    (
      participant_count::double precision * 0.4
      + submission_count::double precision * 0.4
      + recency_decay::double precision * 0.2
    ),
    0
  )
  from stats;
$$;

revoke execute on function public.fn_challenge_discovery_score(uuid)
  from public, anon, authenticated;

create or replace function public.fn_refresh_one_challenge_discovery_score(
  p_challenge_id uuid
)
returns void
language sql
security definer
set search_path = public
as $$
  update public.challenge_definitions
     set discovery_score = public.fn_challenge_discovery_score(p_challenge_id)
   where id = p_challenge_id;
$$;

revoke execute on function public.fn_refresh_one_challenge_discovery_score(uuid)
  from public, anon, authenticated;

create or replace function public.fn_refresh_challenge_discovery_scores()
returns void
language sql
security definer
set search_path = public
as $$
  with stats as (
    select d.id,
           count(distinct p.id) filter (
             where p.status <> 'withdrew'
           ) as participant_count,
           count(distinct s.id) as submission_count,
           least(
             1.0,
             greatest(
               0.0,
               1.0 - (
                 extract(epoch from (now() - d.created_at)) / 2592000.0
               )
             )
           ) as recency_decay
      from public.challenge_definitions d
      left join public.challenge_participants p
        on p.challenge_id = d.id
      left join public.challenge_submissions s
        on s.challenge_id = d.id
     group by d.id, d.created_at
  )
  update public.challenge_definitions d
     set discovery_score =
       stats.participant_count::double precision * 0.4
       + stats.submission_count::double precision * 0.4
       + stats.recency_decay::double precision * 0.2
    from stats
   where d.id = stats.id;
$$;

revoke execute on function public.fn_refresh_challenge_discovery_scores()
  from public, anon, authenticated;

create or replace function public.refresh_challenge_discovery_from_child()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_challenge_id uuid;
begin
  if tg_op = 'DELETE' then
    v_challenge_id := old.challenge_id;
    if v_challenge_id is not null then
      perform public.fn_refresh_one_challenge_discovery_score(v_challenge_id);
    end if;
    return old;
  end if;

  v_challenge_id := new.challenge_id;
  if v_challenge_id is not null then
    perform public.fn_refresh_one_challenge_discovery_score(v_challenge_id);
  end if;
  return new;
end;
$$;

revoke execute on function public.refresh_challenge_discovery_from_child()
  from public, anon, authenticated;

drop trigger if exists refresh_challenge_discovery_after_participants
  on public.challenge_participants;
create trigger refresh_challenge_discovery_after_participants
  after insert or update or delete on public.challenge_participants
  for each row execute function public.refresh_challenge_discovery_from_child();

drop trigger if exists refresh_challenge_discovery_after_submissions
  on public.challenge_submissions;
create trigger refresh_challenge_discovery_after_submissions
  after insert or update or delete on public.challenge_submissions
  for each row execute function public.refresh_challenge_discovery_from_child();

create or replace function public.create_post_for_accepted_challenge_submission()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_keyword text;
  v_media_types text[];
begin
  if new.status <> 'accepted'
      or coalesce(old.status::text, '') = 'accepted' then
    return new;
  end if;

  select coalesce(hashtag_keyword, hashtag)
    into v_keyword
    from public.challenge_definitions
   where id = new.challenge_id;

  if v_keyword is null then
    return new;
  end if;

  if exists (
    select 1
      from public.posts
     where challenge_definition_id = new.challenge_id
       and user_id = new.user_id
  ) then
    return new;
  end if;

  select coalesce(
    array_agg(
      case
        when lower(url) ~ '\.(mp4|mov|m4v|webm)(\?.*)?$' then 'video'
        else 'image'
      end
    ),
    '{}'::text[]
  )
    into v_media_types
    from unnest(coalesce(new.media_urls, '{}'::text[])) as url;

  insert into public.posts (
    user_id,
    type,
    caption,
    challenge_keyword,
    challenge_definition_id,
    media_urls,
    media_types,
    visibility
  )
  values (
    new.user_id,
    'challenge',
    new.caption,
    v_keyword,
    new.challenge_id,
    coalesce(new.media_urls, '{}'::text[]),
    v_media_types,
    'public'
  );

  return new;
end;
$$;

revoke execute on function public.create_post_for_accepted_challenge_submission()
  from public, anon, authenticated;

drop trigger if exists create_post_for_accepted_challenge_submission_after_update
  on public.challenge_submissions;
create trigger create_post_for_accepted_challenge_submission_after_update
  after update of status on public.challenge_submissions
  for each row execute function public.create_post_for_accepted_challenge_submission();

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
  new.hashtag_keyword := lower(trim(both '_' from regexp_replace(
    regexp_replace(coalesce(new.hashtag_keyword, new.hashtag), '^#', ''),
    '[^a-zA-Z0-9]+', '_', 'g'
  )));
  new.status := 'draft';
  return new;
end;
$$;

revoke execute on function public.prepare_challenge_definition_insert()
  from public, anon, authenticated;

select public.fn_refresh_challenge_discovery_scores();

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
       where jobname = 'refresh_challenge_discovery_scores_30m';

      perform cron.schedule(
        'refresh_challenge_discovery_scores_30m',
        '*/30 * * * *',
        $job$select public.fn_refresh_challenge_discovery_scores();$job$
      );
    exception
      when others then
        raise notice 'pg_cron job could not be scheduled: %', sqlerrm;
    end;
  else
    raise notice 'pg_cron is unavailable; schedule fn_refresh_challenge_discovery_scores manually.';
  end if;
exception
  when undefined_function or undefined_table then
    raise notice 'pg_cron schema is unavailable; schedule fn_refresh_challenge_discovery_scores manually.';
end $$;
