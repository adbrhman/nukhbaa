-- PostgresFixturePredictionRepository._selectByUserSql on a real database
-- (egr13a): one row per season, 45 bytes per prediction, in the field order
-- the adapter unpacks. The PREPARE body is the adapter's constant with
-- @user_id turned into $1. Rolled back at the end.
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

PREPARE history(uuid) AS
SELECT fp.participant_id AS participant_id,
       c.season_id       AS season_id,
       string_agg(
         uuid_send(fp.id)
           || uuid_send(fp.fixture_id)
           || int2send(fp.home_goals::int2)
           || int2send(fp.away_goals::int2)
           || boolsend(fp.is_double)
           || timestamptz_send(fp.submitted_at),
         ''::bytea
       )                 AS packed
FROM prediction.fixture_predictions fp
JOIN competition.participants c ON c.id = fp.participant_id
WHERE c.user_id = $1
GROUP BY fp.participant_id, c.season_id;

insert into competition.competitions (id, name, format, visibility) values
  ('e1300000-0000-4000-8000-000000000001', 'Monthly', 'football_scoreline', 'public');
insert into competition.seasons (id, competition_id, label, start_at, end_at) values
  ('e1300000-0000-4000-8000-000000000010', 'e1300000-0000-4000-8000-000000000001',
   '06/2099', '2099-05-31 21:00Z', '2099-06-30 21:00Z'),
  ('e1300000-0000-4000-8000-000000000011', 'e1300000-0000-4000-8000-000000000001',
   '07/2099', '2099-06-30 21:00Z', '2099-07-31 21:00Z');
-- Far in the future, so the kickoff trigger never refuses these writes.
insert into competition.fixture_schedules (fixture_id, home_team, away_team, kickoff_at) values
  ('e1300000-0000-4000-8000-0000000000f1', 'A', 'B', '2099-06-01 18:00Z'),
  ('e1300000-0000-4000-8000-0000000000f2', 'C', 'D', '2099-06-02 18:00Z'),
  ('e1300000-0000-4000-8000-0000000000f3', 'E', 'F', '2099-07-01 18:00Z');
insert into competition.season_fixtures (season_id, fixture_id, display_order) values
  ('e1300000-0000-4000-8000-000000000010', 'e1300000-0000-4000-8000-0000000000f1', 0),
  ('e1300000-0000-4000-8000-000000000010', 'e1300000-0000-4000-8000-0000000000f2', 1),
  ('e1300000-0000-4000-8000-000000000011', 'e1300000-0000-4000-8000-0000000000f3', 0);

insert into auth.users (id, email, email_confirmed_at) values
  ('00000000-0000-4000-8e13-000000000001', 'h1@t.io', now()),
  ('00000000-0000-4000-8e13-000000000002', 'h2@t.io', now()),
  ('00000000-0000-4000-8e13-000000000003', 'h3@t.io', now());
insert into identity.users (id, email, display_name, created_at) values
  ('00000000-0000-4000-8e13-000000000001', 'h1@t.io', 'H1', '2099-05-01'),
  ('00000000-0000-4000-8e13-000000000002', 'h2@t.io', 'H2', '2099-05-01'),
  ('00000000-0000-4000-8e13-000000000003', 'h3@t.io', 'H3', '2099-05-01');
insert into competition.participants (id, season_id, user_id, joined_at) values
  ('e1300000-0000-4000-8000-0000000000a1', 'e1300000-0000-4000-8000-000000000010',
   '00000000-0000-4000-8e13-000000000001', '2099-06-01'),
  ('e1300000-0000-4000-8000-0000000000a2', 'e1300000-0000-4000-8000-000000000011',
   '00000000-0000-4000-8e13-000000000001', '2099-07-01'),
  ('e1300000-0000-4000-8000-0000000000b1', 'e1300000-0000-4000-8000-000000000010',
   '00000000-0000-4000-8e13-000000000002', '2099-06-01');
insert into prediction.fixture_predictions
  (id, fixture_id, participant_id, home_goals, away_goals, is_double, submitted_at) values
  ('e1300000-0000-4000-8000-0000000000c1', 'e1300000-0000-4000-8000-0000000000f1',
   'e1300000-0000-4000-8000-0000000000a1', 0, 99, true,  '2099-05-20 10:11:12.123456Z'),
  ('e1300000-0000-4000-8000-0000000000c2', 'e1300000-0000-4000-8000-0000000000f2',
   'e1300000-0000-4000-8000-0000000000a1', 3, 1,  false, '2099-05-21 00:00:00Z'),
  ('e1300000-0000-4000-8000-0000000000c3', 'e1300000-0000-4000-8000-0000000000f3',
   'e1300000-0000-4000-8000-0000000000a2', 2, 2,  false, '2099-06-30 23:59:59.999999Z'),
  ('e1300000-0000-4000-8000-0000000000c4', 'e1300000-0000-4000-8000-0000000000f1',
   'e1300000-0000-4000-8000-0000000000b1', 1, 0,  false, '2099-05-22 00:00:00Z');

create temp table held as
  execute history('00000000-0000-4000-8e13-000000000001');

create temp view unpacked as
select h.participant_id, h.season_id,
       substring(h.packed from n * 45 + 1 for 45) as r
from held h, generate_series(0, length(h.packed) / 45 - 1) as n;

select pg_temp.check((select count(*) from held) = 2, 'one row per season');
select pg_temp.check(
  (select bool_and(length(packed) % 45 = 0) and sum(length(packed)) = 3 * 45
     from held),
  '45 bytes per prediction, only the asking player''s');
select pg_temp.check(
  (select count(*)
     from unpacked u
     join prediction.fixture_predictions fp
       on uuid_send(fp.id) = substring(u.r from 1 for 16)
     join competition.participants c on c.id = fp.participant_id
    where fp.participant_id = u.participant_id
      and c.season_id = u.season_id
      and substring(u.r from 17 for 16) = uuid_send(fp.fixture_id)
      and get_byte(u.r, 32) * 256 + get_byte(u.r, 33) = fp.home_goals
      and get_byte(u.r, 34) * 256 + get_byte(u.r, 35) = fp.away_goals
      and get_byte(u.r, 36) = fp.is_double::int
      and substring(u.r from 38 for 8) = int8send(
            (extract(epoch from
               fp.submitted_at - timestamptz '2000-01-01 00:00:00Z')
             * 1000000)::bigint)) = 3,
  'every field where the adapter reads it, microseconds since 2000');

create temp table nobody as
  execute history('00000000-0000-4000-8e13-000000000003');
select pg_temp.check((select count(*) from nobody) = 0,
  'a player with no prediction gets no row');

rollback;
