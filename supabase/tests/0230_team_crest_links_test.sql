-- Test for script 395 (migration 0230): the owner's team crest links, their
-- path and size checks, the replacement by a second upload and the
-- `uploaded` event. The PREPARE-free function `pg_temp.upload` is the one
-- statement script 398a will run (the link, its replacement and the event in
-- one statement), with its parameters as function arguments. Rolled back at
-- the end.
\set ON_ERROR_STOP on
begin;

create function pg_temp.check(ok boolean, label text) returns void
language plpgsql as $$
begin
  if ok is not true then
    raise exception 'FAILED: %', label;
  end if;
  raise notice 'ok - %', label;
end $$;

-- A statement that must be refused with constraint [name] (any refusal
-- when [name] is null).
create function pg_temp.refused(stmt text, name text, label text)
returns void language plpgsql as $$
declare
  v_name text;
begin
  begin
    execute stmt;
  exception when others then
    get stacked diagnostics v_name = constraint_name;
    perform pg_temp.check(name is null or v_name = name, label || ' (' || coalesce(v_name, sqlerrm) || ')');
    return;
  end;
  raise exception 'FAILED: % (not refused)', label;
end $$;

-- The link, its replacement and the event, in one statement.
create function pg_temp.upload(p_team uuid, p_path text, p_size integer,
                               p_by uuid, p_reason text)
returns setof bigint
language sql as $f$
WITH linked AS (
  INSERT INTO media.team_crest_links (team_id, object_path, byte_size, uploaded_by)
  VALUES (p_team::uuid, p_path::text, p_size::integer, p_by::uuid)
  ON CONFLICT (team_id) DO UPDATE
  SET object_path = excluded.object_path,
      byte_size = excluded.byte_size,
      uploaded_at = now(),
      uploaded_by = excluded.uploaded_by
  RETURNING team_id
)
INSERT INTO media.crest_events (slug, action, reason, actor_id, team_id)
SELECT NULL, 'uploaded', p_reason::text, p_by::uuid, l.team_id
FROM linked l
RETURNING id
$f$;

-- Ids: team X is c2300000-0000-4000-8000-00000000000X; the owner is
-- 00000000-0000-4000-8230-000000000001.
create function pg_temp.t(x text) returns uuid language sql immutable as $$
  select ('c2300000-0000-4000-8000-00000000000' || x)::uuid
$$;

insert into auth.users (id, email, email_confirmed_at)
values ('00000000-0000-4000-8230-000000000001', 'o230@t.io', now());
insert into identity.users (id, email, display_name, role)
values ('00000000-0000-4000-8230-000000000001', 'o230@t.io', 'Owner', 'admin');

insert into football_data.teams (id, name) values
  (pg_temp.t('a'), 'Team A 230'),
  (pg_temp.t('b'), 'Team B 230'),
  (pg_temp.t('c'), 'Team C 230');

do $$
declare
  o uuid := '00000000-0000-4000-8230-000000000001';
  a uuid := pg_temp.t('a');
  b uuid := pg_temp.t('b');
  c uuid := pg_temp.t('c');
  v_events int;
begin
  perform pg_temp.check(
    exists (select 1 from ops.applied_migrations
             where version = '0230_team_crest_links'),
    '0230 records itself');
  perform pg_temp.check(
    (select relrowsecurity from pg_class
      where oid = 'media.team_crest_links'::regclass),
    'row level security on');
  perform pg_temp.check(
    not has_table_privilege('anon', 'media.team_crest_links', 'select,insert,update,delete')
    and not has_table_privilege('authenticated', 'media.team_crest_links', 'select,insert,update,delete'),
    'no grant to anon or authenticated');
  perform pg_temp.check(
    exists (select 1 from pg_indexes
             where schemaname = 'media' and indexname = 'crest_events_team_idx'),
    'the events of a team are indexed');
  perform pg_temp.check(
    (select count(*) from media.club_crests where status = 'active') = 235,
    'the 235 club crests of 0210 are untouched');

  -- A first upload: the link and its event.
  perform pg_temp.check(
    (select count(*) from pg_temp.upload(a,
       'teams/' || a::text || '.1a2b3c4d.png', 1000, o, 'owner upload')) = 1,
    'an upload writes one event');
  perform pg_temp.check(
    (select object_path || '|' || byte_size || '|' || uploaded_by::text
       from media.team_crest_links where team_id = a)
      = 'teams/' || a::text || '.1a2b3c4d.png|1000|' || o::text,
    'the link keeps the path, the size and the uploader');
  perform pg_temp.check(
    (select slug is null and team_id = a and actor_id = o and reason = 'owner upload'
       from media.crest_events where action = 'uploaded' and team_id = a),
    'the uploaded event: no slug, the team, the actor and the reason');

  -- A second upload for the same team replaces the first.
  perform pg_temp.check(
    (select count(*) from pg_temp.upload(a,
       'teams/' || a::text || '.ffffffff.png', 262144, o, 'owner upload again')) = 1,
    'a second upload writes its event');
  perform pg_temp.check(
    (select count(*) from media.team_crest_links where team_id = a) = 1
    and (select object_path from media.team_crest_links where team_id = a)
      = 'teams/' || a::text || '.ffffffff.png'
    and (select byte_size from media.team_crest_links where team_id = a) = 262144,
    'the second upload replaces the first (one row, the new path, 262144 is allowed)');
  select count(*) into v_events from media.crest_events
   where action = 'uploaded' and team_id = a;
  perform pg_temp.check(v_events = 2, 'both uploads stay in the log');

  -- The smallest file is allowed; a link without an uploader too.
  perform pg_temp.check(
    (select count(*) from pg_temp.upload(b,
       'teams/' || b::text || '.00000000.png', 1, null, 'one byte')) = 1,
    'one byte is allowed, and no uploader');

  -- What is refused.
  perform pg_temp.refused(format(
    $q$insert into media.team_crest_links (team_id, object_path, byte_size)
       values (%L, %L, 10)$q$, c, 'teams/' || a::text || '.1a2b3c4d.png'),
    'team_crest_links_path_check', 'a path of another team');
  perform pg_temp.refused(format(
    $q$insert into media.team_crest_links (team_id, object_path, byte_size)
       values (%L, %L, 10)$q$, c, 'clubs/arsenal.c031bbff.png'),
    'team_crest_links_path_check', 'a club crest path');
  perform pg_temp.refused(format(
    $q$insert into media.team_crest_links (team_id, object_path, byte_size)
       values (%L, %L, 10)$q$, c, 'teams/' || c::text || '.1A2B3C4D.png'),
    'team_crest_links_path_check', 'upper case hex');
  perform pg_temp.refused(format(
    $q$insert into media.team_crest_links (team_id, object_path, byte_size)
       values (%L, %L, 10)$q$, c, 'teams/' || c::text || '.1a2b3c4.png'),
    'team_crest_links_path_check', 'seven hex');
  perform pg_temp.refused(format(
    $q$insert into media.team_crest_links (team_id, object_path, byte_size)
       values (%L, %L, 10)$q$, c, 'teams/' || c::text || '.1a2b3c4d.jpg'),
    'team_crest_links_path_check', 'not a png');
  perform pg_temp.refused(format(
    $q$insert into media.team_crest_links (team_id, object_path, byte_size)
       values (%L, %L, 10)$q$, c, 'teams/' || c::text || '.1a2b3c4d.png/x'),
    'team_crest_links_path_check', 'a path with a tail');
  perform pg_temp.refused(format(
    $q$insert into media.team_crest_links (team_id, object_path, byte_size)
       values (%L, %L, 0)$q$, c, 'teams/' || c::text || '.1a2b3c4d.png'),
    'team_crest_links_size_check', 'an empty file');
  perform pg_temp.refused(format(
    $q$insert into media.team_crest_links (team_id, object_path, byte_size)
       values (%L, %L, 262145)$q$, c, 'teams/' || c::text || '.1a2b3c4d.png'),
    'team_crest_links_size_check', 'a file over 262144 bytes');
  perform pg_temp.refused(format(
    $q$insert into media.team_crest_links (team_id, object_path, byte_size)
       values (%L, %L, 10)$q$, '00000000-0000-4000-8230-0000000000ff',
       'teams/00000000-0000-4000-8230-0000000000ff.1a2b3c4d.png'),
    'team_crest_links_team_fkey', 'a team that does not exist');
  perform pg_temp.check(
    (select count(*) from media.team_crest_links where team_id = c) = 0,
    'nothing was written for the refused ones');

  -- The log: the new action, and what it refuses.
  perform pg_temp.refused(
    $q$insert into media.crest_events (slug, action, reason)
       values ('arsenal', 'uploaded', 'x')$q$,
    'crest_events_uploaded_slug_check', 'an upload has no club slug');
  perform pg_temp.refused(
    $q$insert into media.crest_events (action, reason)
       values ('renamed', 'x')$q$,
    'crest_events_action_check', 'an unknown action');
  perform pg_temp.refused(
    $q$insert into media.crest_events (action, reason)
       values ('uploaded', '  ')$q$,
    'crest_events_reason_check', 'a blank reason');
  insert into media.crest_events (slug, action, reason)
  values ('arsenal', 'hidden', 'old one'), (null, 'clubs_off', 'old two');
  perform pg_temp.check(
    (select count(*) from media.crest_events
      where reason in ('old one', 'old two')) = 2,
    'the old actions still work');
end $$;

-- A deleted team takes its link; its events stay with no team.
delete from football_data.teams where id = pg_temp.t('b');
select pg_temp.check(
  not exists (select 1 from media.team_crest_links where team_id = pg_temp.t('b')),
  'a deleted team takes its link with it');
select pg_temp.check(
  (select count(*) from media.crest_events
    where action = 'uploaded' and team_id is null
      and reason = 'one byte') = 1,
  'its event stays in the log, with no team');

rollback;
