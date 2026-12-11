-- ============================================================================
-- Migration 0239: the prediction change log stores the writer, not the query
--
-- Why: the database is on the Free plan (500 MB). On the live database,
-- 2026-12-11, prediction.fixture_prediction_changes.source held
-- left(current_query(), 200) on every row, and only two distinct values
-- existed (the server's fixed INSERT and UPDATE statements): 24.6 MB of
-- repeated text in a 50 MB table. The operation is already in "op".
--
-- What: log_fixture_prediction_change() (0211) now writes application_name
-- when it is 'nukhbaa-server' or 'Supavisor' (the test ops.cache_epoch_on_write
-- uses, 0233). Any other writer (SQL Editor, a merge script) keeps its query
-- text, prefixed by its application_name or session_user, so the forensic
-- value of the column stays. The old rows whose source is one of the two
-- fixed statements are set to 'nukhbaa-server'; no other row is touched.
--
-- The log is append-only (trigger fixture_prediction_changes_append_only), so
-- the update step disables that trigger and enables it again inside this
-- transaction. ALTER TABLE takes a lock that blocks writes to the log for the
-- length of the transaction: apply in a quiet hour.
--
-- Both steps were run by hand in the SQL Editor before this file was written
-- (160,812 rows rewritten; table 50 -> 26 MB, database 310 -> 286 MB after a
-- manual vacuum full): applying it there only records it. VACUUM FULL cannot
-- run in a transaction and is not part of this file.
--
-- 0237 is reserved for the friend duel teams (tmd01).
--
-- Apply BEFORE pushing (migration-drift). Safe to re-run.
-- ============================================================================

begin;

create or replace function prediction.log_fixture_prediction_change()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_app    text := coalesce(current_setting('application_name', true), '');
  v_source text;
begin
  v_source := case
    when v_app in ('nukhbaa-server', 'Supavisor') then v_app
    else left(coalesce(nullif(v_app, ''), session_user) || ': ' || current_query(), 200)
  end;

  if tg_op = 'INSERT' then
    insert into prediction.fixture_prediction_changes
      (prediction_id, fixture_id, participant_id, op,
       new_home, new_away, new_double, source)
    values (new.id, new.fixture_id, new.participant_id, 'insert',
            new.home_goals, new.away_goals, new.is_double, v_source);
    return new;
  elsif tg_op = 'UPDATE' then
    insert into prediction.fixture_prediction_changes
      (prediction_id, fixture_id, participant_id, op,
       old_home, old_away, old_double, new_home, new_away, new_double,
       old_fixture_id, source)
    values (new.id, new.fixture_id, new.participant_id, 'update',
            old.home_goals, old.away_goals, old.is_double,
            new.home_goals, new.away_goals, new.is_double,
            case when old.fixture_id is distinct from new.fixture_id
                 then old.fixture_id end,
            v_source);
    return new;
  end if;
  insert into prediction.fixture_prediction_changes
    (prediction_id, fixture_id, participant_id, op,
     old_home, old_away, old_double, source)
  values (old.id, old.fixture_id, old.participant_id, 'delete',
          old.home_goals, old.away_goals, old.is_double, v_source);
  return old;
end;
$function$;

alter table prediction.fixture_prediction_changes
  disable trigger fixture_prediction_changes_append_only;

update prediction.fixture_prediction_changes
   set source = 'nukhbaa-server'
 where source ~ '^(UPDATE|INSERT INTO) prediction\.fixture_predictions\s';

alter table prediction.fixture_prediction_changes
  enable trigger fixture_prediction_changes_append_only;

insert into ops.applied_migrations (version)
values ('0239_prediction_change_source_tag')
on conflict (version) do nothing;

commit;

-- Verification (read-only):
-- select version from ops.applied_migrations
--  where version = '0239_prediction_change_source_tag';            -- 1 row
-- select tgenabled from pg_trigger
--  where tgname = 'fixture_prediction_changes_append_only';        -- O
-- select source, count(*) from prediction.fixture_prediction_changes
--  group by 1 order by 2 desc limit 5;   -- no row starts with UPDATE/INSERT INTO
