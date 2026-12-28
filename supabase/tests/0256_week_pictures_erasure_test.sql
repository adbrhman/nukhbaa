-- Migration 0256 (script rdm09a): deleting an account erases its week
-- champion and week podium pictures, superseded rows included, and nothing
-- else. Rolled back at the end.
\set ON_ERROR_STOP on
begin;

-- What the stubs lack and identity.delete_account touches (rolled back).
alter table auth.users
  add column if not exists phone text,
  add column if not exists raw_user_meta_data jsonb,
  add column if not exists banned_until timestamptz,
  add column if not exists updated_at timestamptz;
create table if not exists auth.refresh_tokens (user_id text);
create table if not exists auth.sessions (user_id uuid);
create table if not exists auth.identities (user_id uuid);

create function pg_temp.check(ok boolean, label text) returns void
language plpgsql as $$
begin
  if ok is not true then
    raise exception 'FAILED: %', label;
  end if;
  raise notice 'ok - %', label;
end $$;

-- True when [stmt] raises an error whose message holds [needle]; false when
-- it runs; any other error fails the test.
create function pg_temp.refused(stmt text, needle text) returns boolean
language plpgsql as $$
begin
  execute stmt;
  return false;
exception when others then
  if position(needle in sqlerrm) > 0 then
    return true;
  end if;
  raise exception 'WRONG ERROR for [%]: %', left(stmt, 90), sqlerrm;
end $$;

create function pg_temp.u(n integer) returns uuid
language sql immutable as $$
  select ('00000000-0000-4000-8256-00000000000' || n)::uuid
$$;

-- Player 1 deletes his account; players 2 and 5 stay; 7 is the owner seat.
insert into competition.competitions (id, name, format, visibility) values
  ('c2560000-0000-4000-8000-000000000001', 'Monthly W256', 'football_scoreline', 'public');
insert into competition.seasons (id, competition_id, label, start_at, end_at) values
  ('c2560000-0000-4000-8000-000000000010', 'c2560000-0000-4000-8000-000000000001',
   '11/2026', '2026-10-31 21:00Z', '2026-11-30 21:00Z');
insert into competition.fixture_schedules
  (fixture_id, home_team, away_team, kickoff_at, hidden_at, is_test) values
  ('c2560000-0000-4000-8000-0000000000f1', 'W256 Home A', 'W256 Away A', '2026-11-03 18:00Z', null, false),
  ('c2560000-0000-4000-8000-0000000000f2', 'W256 Home B', 'W256 Away B', '2026-11-10 18:00Z', null, false);
insert into competition.season_fixtures (season_id, fixture_id, display_order) values
  ('c2560000-0000-4000-8000-000000000010', 'c2560000-0000-4000-8000-0000000000f1', 0),
  ('c2560000-0000-4000-8000-000000000010', 'c2560000-0000-4000-8000-0000000000f2', 1);

do $$
declare
  n integer;
begin
  foreach n in array array[1, 2, 5, 7] loop
    insert into auth.users (id, email, email_confirmed_at)
    values (pg_temp.u(n), 'w256-' || n || '@t.io', now());
    insert into identity.users (id, email, display_name, created_at)
    values (pg_temp.u(n), 'w256-' || n || '@t.io', 'WD256-' || n, '2026-10-01');
    if n <> 7 then
      insert into competition.participants (id, season_id, user_id, joined_at)
      values (('c2560000-0000-4000-8000-00000000a00' || n)::uuid,
              'c2560000-0000-4000-8000-000000000010', pg_temp.u(n), '2026-11-01');
    end if;
  end loop;
end $$;

-- The prediction guards are not under test: the predictions are seeded past
-- them. Player 1 plays both weeks, players 2 and 5 the first.
set local session_replication_role = replica;
insert into prediction.fixture_predictions
  (id, fixture_id, participant_id, home_goals, away_goals, is_double, submitted_at) values
  ('c2560000-0000-4000-8000-00000000b001', 'c2560000-0000-4000-8000-0000000000f1',
   'c2560000-0000-4000-8000-00000000a001', 1, 0, false, '2026-11-03 10:00Z'),
  ('c2560000-0000-4000-8000-00000000b002', 'c2560000-0000-4000-8000-0000000000f2',
   'c2560000-0000-4000-8000-00000000a001', 1, 0, false, '2026-11-10 10:00Z'),
  ('c2560000-0000-4000-8000-00000000b003', 'c2560000-0000-4000-8000-0000000000f1',
   'c2560000-0000-4000-8000-00000000a002', 1, 0, false, '2026-11-03 10:00Z'),
  ('c2560000-0000-4000-8000-00000000b004', 'c2560000-0000-4000-8000-0000000000f1',
   'c2560000-0000-4000-8000-00000000a005', 1, 0, false, '2026-11-03 10:00Z');
set local session_replication_role = origin;

-- Week 1: player 1 crowned, then replaced by player 2. Week 2: player 1.
insert into competition.week_champions
  (week_start, user_id, points, exact_count, decided_count, source, crowned_at,
   crowned_by, photo_bytes, photo_mime, photo_updated_at)
values ('2026-11-02', pg_temp.u(1), 9, 1, 3, 'auto', '2026-11-09 01:00Z',
        pg_temp.u(7), '\x01'::bytea, 'image/png', '2026-11-09 01:00Z');
update competition.week_champions
   set superseded_at = '2026-11-09 02:00Z', superseded_by = pg_temp.u(7)
 where week_start = '2026-11-02';
insert into competition.week_champions
  (week_start, user_id, points, exact_count, decided_count, source, crowned_at,
   crowned_by, photo_bytes, photo_mime, photo_updated_at)
values ('2026-11-02', pg_temp.u(2), 8, 1, 3, 'auto', '2026-11-09 02:00Z',
        pg_temp.u(7), '\x02'::bytea, 'image/png', '2026-11-09 02:00Z'),
       ('2026-11-09', pg_temp.u(1), 7, 1, 3, 'auto', '2026-11-16 01:00Z',
        pg_temp.u(7), '\x03'::bytea, 'image/png', '2026-11-16 01:00Z');

-- Week 1 podium: player 1's second place, superseded and set again; player 5
-- third.
insert into competition.week_podium
  (week_start, place, user_id, points, exact_count, decided_count, set_at,
   set_by, photo_bytes, photo_mime, photo_updated_at)
values ('2026-11-02', 2, pg_temp.u(1), 6, 1, 3, '2026-11-09 02:05Z',
        pg_temp.u(7), '\x04'::bytea, 'image/png', '2026-11-09 02:05Z');
update competition.week_podium
   set superseded_at = '2026-11-09 03:00Z', superseded_by = pg_temp.u(7)
 where week_start = '2026-11-02' and place = 2;
insert into competition.week_podium
  (week_start, place, user_id, points, exact_count, decided_count, set_at,
   set_by, photo_bytes, photo_mime, photo_updated_at)
values ('2026-11-02', 2, pg_temp.u(1), 6, 1, 3, '2026-11-09 03:00Z',
        pg_temp.u(7), '\x05'::bytea, 'image/png', '2026-11-09 03:00Z'),
       ('2026-11-02', 3, pg_temp.u(5), 5, 0, 3, '2026-11-09 03:00Z',
        pg_temp.u(7), '\x06'::bytea, 'image/png', '2026-11-09 03:00Z');

-- A live account's superseded row stays final, an erasure included.
select pg_temp.check(pg_temp.refused($q$
  update competition.week_champions
     set photo_bytes = null, photo_mime = null, photo_updated_at = null
   where user_id = pg_temp.u(1) and superseded_at is not null
$q$, 'a superseded crowning is final'),
  'a live account''s superseded crowning keeps its picture');
select pg_temp.check(pg_temp.refused($q$
  update competition.week_podium
     set photo_bytes = null, photo_mime = null, photo_updated_at = null
   where user_id = pg_temp.u(1) and superseded_at is not null
$q$, 'a superseded place is final'),
  'a live account''s superseded place keeps its picture');

select pg_temp.check(identity.delete_account(pg_temp.u(1)),
  'a week champion with superseded rows deletes his account');

select pg_temp.check(
  (select count(*) from competition.week_champions
    where user_id = pg_temp.u(1)
      and photo_bytes is null and photo_mime is null and photo_updated_at is null) = 2,
  'both champion pictures are erased and both records stay');
select pg_temp.check(
  (select count(*) from competition.week_podium
    where user_id = pg_temp.u(1)
      and photo_bytes is null and photo_mime is null and photo_updated_at is null) = 2,
  'both podium pictures are erased and both records stay');
select pg_temp.check(
  (select photo_bytes = '\x02'::bytea from competition.week_champions
    where user_id = pg_temp.u(2))
  and (select photo_bytes = '\x06'::bytea from competition.week_podium
        where user_id = pg_temp.u(5)),
  'other players'' pictures are not touched');

-- A superseded row of a deleted account takes nothing but the erasure.
select pg_temp.check(pg_temp.refused($q$
  update competition.week_champions
     set photo_bytes = '\x07', photo_mime = 'image/png', photo_updated_at = now()
   where user_id = pg_temp.u(1) and superseded_at is not null
$q$, 'a superseded crowning is final'),
  'no new picture on a superseded crowning');
select pg_temp.check(pg_temp.refused($q$
  update competition.week_champions set points = 99
   where user_id = pg_temp.u(1) and superseded_at is not null
$q$, 'only the picture may change'),
  'the points of a superseded crowning stay frozen');
select pg_temp.check(pg_temp.refused($q$
  update competition.week_podium set superseded_at = now()
   where user_id = pg_temp.u(1) and superseded_at is not null
$q$, 'a superseded place is final'),
  'the archive stamp of a superseded place stays');
select pg_temp.check(pg_temp.refused($q$
  delete from competition.week_podium where user_id = pg_temp.u(1)
$q$, 'a place is never deleted'),
  'a place is still never deleted');

select pg_temp.check(
  not has_function_privilege('authenticated',
    'competition.forget_deleted_week_pictures()', 'execute'),
  'the app''s roles cannot run the erasure');
select pg_temp.check(
  exists (select 1 from ops.applied_migrations where version = '0256_week_pictures_erasure'),
  '0256 is recorded as applied');

rollback;
