-- 0238: after every migration has run (0211 creates them, 0238 drops them)
-- the two unused indexes of prediction.fixture_prediction_changes are gone;
-- the log keeps its primary key and both triggers; the migration recorded
-- itself. What the log records is covered by
-- 0211_prediction_change_log_test.sql. Reads only, rolled back.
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

select pg_temp.check(
  to_regclass('prediction.fixture_prediction_changes_participant_idx') is null,
  'the participant index is gone');

select pg_temp.check(
  to_regclass('prediction.fixture_prediction_changes_fixture_idx') is null,
  'the fixture index is gone');

select pg_temp.check(
  to_regclass('prediction.fixture_prediction_changes_pkey') is not null,
  'the primary key index stays');

select pg_temp.check(
  exists (select 1 from pg_trigger
           where tgrelid = 'prediction.fixture_predictions'::regclass
             and tgname = 'fixture_predictions_z_change_log'
             and tgenabled = 'O'),
  'a write of a prediction is still logged');

select pg_temp.check(
  exists (select 1 from pg_trigger
           where tgrelid = 'prediction.fixture_prediction_changes'::regclass
             and tgname = 'fixture_prediction_changes_append_only'
             and tgenabled = 'O'),
  'the log is still append-only');

select pg_temp.check(
  (select count(*) = 1 from ops.applied_migrations
    where version = '0238_drop_prediction_change_indexes'),
  'the migration recorded itself');

rollback;
