-- 0239: the prediction change log stores the writer's name, not the query.
-- The app's session ('nukhbaa-server', or 'Supavisor' behind the pooler) is
-- logged by that name; any other writer keeps its query text, prefixed by
-- its application_name (or session_user when it has none) and cut at 200
-- characters. The log stays append-only and the migration recorded itself.
-- The one-off rewrite of the old rows ran by hand on the live database
-- (checked there with the query in the migration's footer); this test
-- starts from an empty log. What else the log records is covered by
-- 0211_prediction_change_log_test.sql. Rolled back.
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

insert into competition.competitions (id, name, format, visibility) values
  ('c2390000-0000-4000-8000-000000000001', 'Monthly 239', 'football_scoreline', 'public');
insert into competition.seasons (id, competition_id, label, start_at, end_at) values
  ('c2390000-0000-4000-8000-000000000002', 'c2390000-0000-4000-8000-000000000001',
   '11/2097', '2097-10-31 21:00Z', '2097-11-30 21:00Z');
insert into auth.users (id, email, email_confirmed_at) values
  ('c2390000-0000-4000-8000-000000000003', 't1@nk239.io', now());
insert into identity.users (id, email, display_name) values
  ('c2390000-0000-4000-8000-000000000003', 't1@nk239.io', 'Tester 239');
insert into competition.participants (id, season_id, user_id, joined_at) values
  ('c2390000-0000-4000-8000-000000000005', 'c2390000-0000-4000-8000-000000000002',
   'c2390000-0000-4000-8000-000000000003', now());
insert into competition.fixture_schedules (fixture_id, home_team, away_team, kickoff_at) values
  ('c2390000-0000-4000-8000-000000000007', 'Morocco 239', 'Niger 239', '2097-11-13 20:00Z');
insert into competition.season_fixtures (season_id, fixture_id, display_order) values
  ('c2390000-0000-4000-8000-000000000002', 'c2390000-0000-4000-8000-000000000007', 1);

-- 1: the server's own session.
set local application_name = 'nukhbaa-server';
INSERT INTO prediction.fixture_predictions
  (id, fixture_id, participant_id, home_goals, away_goals, is_double,
   submitted_at)
VALUES ('c2390000-0000-4000-8000-000000000008', 'c2390000-0000-4000-8000-000000000007',
        'c2390000-0000-4000-8000-000000000005', 5, 1, false, now());

-- 2: the same writes arriving through the pooler.
set local application_name = 'Supavisor';
UPDATE prediction.fixture_predictions
SET home_goals = 5, away_goals = 0, is_double = false, submitted_at = now()
WHERE id = 'c2390000-0000-4000-8000-000000000008';

-- 3: the SQL Editor keeps its statement.
set local application_name = 'supabase/dashboard-query-editor';
update prediction.fixture_predictions set home_goals = 4
 where id = 'c2390000-0000-4000-8000-000000000008';

-- 4: a session with no name: the database user stands in.
set local application_name = '';
update prediction.fixture_predictions set home_goals = 3
 where id = 'c2390000-0000-4000-8000-000000000008';

-- 5: a long statement is cut at 200 characters.
set local application_name = 'merge-script';
update prediction.fixture_predictions set home_goals = 2
 where id = 'c2390000-0000-4000-8000-000000000008'
   and 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' <> '';

-- 6: a delete by the server.
set local application_name = 'nukhbaa-server';
delete from prediction.fixture_predictions
 where id = 'c2390000-0000-4000-8000-000000000008';

do $$
declare
  v text[];
begin
  select array_agg(source order by id)
    into v
    from prediction.fixture_prediction_changes
   where prediction_id = 'c2390000-0000-4000-8000-000000000008';

  perform pg_temp.check(array_length(v, 1) = 6, 'six writes, six lines');
  perform pg_temp.check(v[1] = 'nukhbaa-server',
    'the server''s insert names the server, not the statement');
  perform pg_temp.check(v[2] = 'Supavisor',
    'a write through the pooler names the pooler');
  perform pg_temp.check(
    v[3] like 'supabase/dashboard-query-editor: %'
      and v[3] ilike '%update prediction.fixture_predictions%',
    'the SQL Editor keeps its name and its statement');
  perform pg_temp.check(
    left(v[4], length(session_user) + 2) = session_user || ': '
      and v[4] ilike '%update prediction.fixture_predictions%',
    'no application_name: the database user and the statement');
  perform pg_temp.check(
    v[5] like 'merge-script: %' and length(v[5]) = 200,
    'another writer''s line is cut at 200 characters');
  perform pg_temp.check(v[6] = 'nukhbaa-server',
    'the server''s delete names the server');
end $$;

select pg_temp.check(
  exists (select 1 from pg_trigger
           where tgrelid = 'prediction.fixture_prediction_changes'::regclass
             and tgname = 'fixture_prediction_changes_append_only'
             and tgenabled = 'O'),
  'the log is still append-only (trigger enabled)');

select pg_temp.check(
  (select count(*) = 1 from ops.applied_migrations
    where version = '0239_prediction_change_source_tag'),
  'the migration recorded itself');

rollback;
