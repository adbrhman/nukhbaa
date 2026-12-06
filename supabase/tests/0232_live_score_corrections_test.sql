-- End-to-end test for migration 0232: the admins' corrections of running
-- scores. A set and a clear are kept with who and when; the standing
-- correction of a fixture is its latest row; malformed rows are refused by
-- the constraint that names the reason; a kept row is never changed or
-- deleted; the migration recorded itself. Rolled back at the end, so it can
-- run any number of times on the same database.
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

-- 'none' when [stmt] runs; otherwise 'SQLSTATE/constraint' of the refusal, so
-- a typo in a statement cannot pass as the refusal under test.
create function pg_temp.refusal(stmt text) returns text
language plpgsql as $$
declare
  v_state text;
  v_constraint text;
begin
  execute stmt;
  return 'none';
exception when others then
  get stacked diagnostics v_state = returned_sqlstate,
                          v_constraint = constraint_name;
  return v_state || '/' || coalesce(v_constraint, '');
end $$;

insert into auth.users (id, email, email_confirmed_at) values
  ('00000000-0232-4000-8232-000000000001', 'lc1@t.io', now()),
  ('00000000-0232-4000-8232-000000000002', 'lc2@t.io', now());
insert into identity.users (id, email, display_name, role) values
  ('00000000-0232-4000-8232-000000000001', 'lc1@t.io', 'Admin One', 'admin'),
  ('00000000-0232-4000-8232-000000000002', 'lc2@t.io', 'Admin Two', 'admin');

-- Two matches: fa is corrected (and corrected again, then taken back), fb
-- is corrected once and left standing.
insert into competition.fixture_schedules
  (fixture_id, home_team, away_team, kickoff_at) values
  ('00000000-0232-4000-8232-0000000000fa', 'Home A', 'Away A', '2026-12-06 18:00Z'),
  ('00000000-0232-4000-8232-0000000000fb', 'Home B', 'Away B', '2026-12-06 19:00Z');

-- The row the server will write for a correction (Paris FC - Rennes: the
-- provider kept 2-2, the admin says 1-2).
insert into football_data.live_score_corrections
  (fixture_id, action, home_goals, away_goals,
   base_home_goals, base_away_goals, corrected_by)
values ('00000000-0232-4000-8232-0000000000fa', 'set', 1, 2, 2, 2,
        '00000000-0232-4000-8232-000000000001');

select pg_temp.check(
  (select count(*) = 1
          and min(corrected_at) is not null
          and min(home_goals) = 1 and min(away_goals) = 2
          and min(base_home_goals) = 2 and min(base_away_goals) = 2
          and min(corrected_by::text) = '00000000-0232-4000-8232-000000000001'
     from football_data.live_score_corrections
    where fixture_id = '00000000-0232-4000-8232-0000000000fa'),
  'a correction is kept with its figures, its admin and its time');

-- A second correction by another admin, then the correction taken back. Each
-- is a new row; ids order them, whatever the clock says (one transaction
-- gives every row the same now()).
insert into football_data.live_score_corrections
  (fixture_id, action, home_goals, away_goals,
   base_home_goals, base_away_goals, corrected_by)
values ('00000000-0232-4000-8232-0000000000fa', 'set', 0, 2, 2, 2,
        '00000000-0232-4000-8232-000000000002');
insert into football_data.live_score_corrections
  (fixture_id, action, corrected_by)
values ('00000000-0232-4000-8232-0000000000fa', 'clear',
        '00000000-0232-4000-8232-000000000001');
insert into football_data.live_score_corrections
  (fixture_id, action, home_goals, away_goals,
   base_home_goals, base_away_goals, corrected_by)
values ('00000000-0232-4000-8232-0000000000fb', 'set', 3, 0, 3, 1,
        '00000000-0232-4000-8232-000000000002');

select pg_temp.check(
  (select count(*) = 3
     from football_data.live_score_corrections
    where fixture_id = '00000000-0232-4000-8232-0000000000fa'),
  'a correction replaced or taken back leaves every earlier row');

select pg_temp.check(
  (select count(*) = 1
          and min(home_goals) is null and min(away_goals) is null
          and min(base_home_goals) is null and min(base_away_goals) is null
     from football_data.live_score_corrections
    where action = 'clear'),
  'a clear carries no figures');

-- What the server will read at start: the latest row of each fixture; the
-- ones that are a set are the standing corrections. fa ends cleared, so only
-- fb stands, as 3-0 against the provider's 3-1.
select pg_temp.check(
  (select count(*) = 1
          and min(fixture_id::text) = '00000000-0232-4000-8232-0000000000fb'
          and min(home_goals) = 3 and min(away_goals) = 0
          and min(base_home_goals) = 3 and min(base_away_goals) = 1
     from (select distinct on (fixture_id) *
             from football_data.live_score_corrections
            order by fixture_id, id desc) latest
    where latest.action = 'set'),
  'the standing corrections are the latest row of each fixture, when a set');

-- The share of matches corrected needs the distinct fixtures that have a
-- set in the window (hard03c): both fa (although cleared) and fb.
select pg_temp.check(
  (select count(distinct fixture_id) = 2
     from football_data.live_score_corrections
    where action = 'set'
      and corrected_at >= now() - interval '30 days'),
  'the window read counts every match that was ever corrected');

-- Refusals, each by the constraint that says why.
select pg_temp.check(
  pg_temp.refusal($q$insert into football_data.live_score_corrections
    (fixture_id, action, corrected_by)
    values ('00000000-0232-4000-8232-0000000000fa', 'hide',
            '00000000-0232-4000-8232-000000000001')$q$)
    = '23514/live_score_corrections_action_check',
  'only set and clear are actions');

select pg_temp.check(
  pg_temp.refusal($q$insert into football_data.live_score_corrections
    (fixture_id, action, corrected_by)
    values ('00000000-0232-4000-8232-0000000000fa', 'set',
            '00000000-0232-4000-8232-000000000001')$q$)
    = '23514/live_score_corrections_shape_check',
  'a set without its figures is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into football_data.live_score_corrections
    (fixture_id, action, home_goals, away_goals,
     base_home_goals, base_away_goals, corrected_by)
    values ('00000000-0232-4000-8232-0000000000fa', 'set', 1, 2, 2, null,
            '00000000-0232-4000-8232-000000000001')$q$)
    = '23514/live_score_corrections_shape_check',
  'a set missing one of its four figures is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into football_data.live_score_corrections
    (fixture_id, action, home_goals, away_goals,
     base_home_goals, base_away_goals, corrected_by)
    values ('00000000-0232-4000-8232-0000000000fa', 'clear', 1, 2, 2, 2,
            '00000000-0232-4000-8232-000000000001')$q$)
    = '23514/live_score_corrections_shape_check',
  'a clear that carries figures is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into football_data.live_score_corrections
    (fixture_id, action, home_goals, away_goals,
     base_home_goals, base_away_goals, corrected_by)
    values ('00000000-0232-4000-8232-0000000000fa', 'set', 100, 0, 0, 0,
            '00000000-0232-4000-8232-000000000001')$q$)
    = '23514/live_score_corrections_goals_range',
  'a corrected score above 99 goals is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into football_data.live_score_corrections
    (fixture_id, action, home_goals, away_goals,
     base_home_goals, base_away_goals, corrected_by)
    values ('00000000-0232-4000-8232-0000000000fa', 'set', 0, -1, 0, 0,
            '00000000-0232-4000-8232-000000000001')$q$)
    = '23514/live_score_corrections_goals_range',
  'a negative corrected score is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into football_data.live_score_corrections
    (fixture_id, action, home_goals, away_goals,
     base_home_goals, base_away_goals, corrected_by)
    values ('00000000-0232-4000-8232-0000000000fa', 'set', 1, 1, -1, 0,
            '00000000-0232-4000-8232-000000000001')$q$)
    = '23514/live_score_corrections_base_range',
  'a negative provider figure is refused');

-- The provider's figure is not capped at 99: an odd feed never makes an
-- admin's correction fail.
select pg_temp.check(
  pg_temp.refusal($q$insert into football_data.live_score_corrections
    (fixture_id, action, home_goals, away_goals,
     base_home_goals, base_away_goals, corrected_by)
    values ('00000000-0232-4000-8232-0000000000fb', 'set', 1, 0, 120, 0,
            '00000000-0232-4000-8232-000000000001')$q$)
    = 'none',
  'a provider figure above 99 does not stop a correction');

select pg_temp.check(
  pg_temp.refusal($q$insert into football_data.live_score_corrections
    (fixture_id, action, home_goals, away_goals,
     base_home_goals, base_away_goals, corrected_by)
    values ('00000000-0232-4000-8232-0000000000ff', 'set', 1, 0, 1, 0,
            '00000000-0232-4000-8232-000000000001')$q$)
    = '23503/live_score_corrections_fixture_fkey',
  'a correction is of an existing match');

select pg_temp.check(
  pg_temp.refusal($q$insert into football_data.live_score_corrections
    (fixture_id, action, home_goals, away_goals,
     base_home_goals, base_away_goals, corrected_by)
    values ('00000000-0232-4000-8232-0000000000fa', 'set', 1, 0, 1, 0,
            '00000000-0232-4000-8232-0000000000ff')$q$)
    = '23503/live_score_corrections_corrected_by_fkey',
  'a correction is by an existing account');

-- Append-only.
select pg_temp.check(
  pg_temp.refusal($q$update football_data.live_score_corrections
    set home_goals = 9 where action = 'set'$q$) like '23514/%',
  'a kept correction is never changed');

select pg_temp.check(
  pg_temp.refusal($q$delete from football_data.live_score_corrections$q$)
    like '23514/%',
  'a kept correction is never deleted');

-- A match that has corrections cannot be deleted from under
-- them.
select pg_temp.check(
  pg_temp.refusal($q$delete from competition.fixture_schedules
    where fixture_id = '00000000-0232-4000-8232-0000000000fa'$q$)
    = '23503/live_score_corrections_fixture_fkey',
  'a corrected match is not deleted');

-- Nothing is open to the API roles.
select pg_temp.check(
  (select relrowsecurity
     from pg_class
    where oid = 'football_data.live_score_corrections'::regclass)
  and not has_table_privilege('anon',
        'football_data.live_score_corrections', 'select')
  and not has_table_privilege('authenticated',
        'football_data.live_score_corrections', 'select')
  and not has_table_privilege('authenticated',
        'football_data.live_score_corrections', 'insert'),
  'the table is server-only: RLS on, nothing granted to anon or authenticated');

select pg_temp.check(
  (select count(*) = 1 from ops.applied_migrations
    where version = '0232_live_score_corrections'),
  'the migration recorded itself');

rollback;
