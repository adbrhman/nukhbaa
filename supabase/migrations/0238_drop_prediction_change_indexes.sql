-- ============================================================================
-- Migration 0238: two unused indexes of the prediction change log are dropped
--
-- Two indexes only. No row of any table is written, changed or removed
-- (but for this migration's own line in ops.applied_migrations), and the
-- log's rows, primary key and triggers (0211) stay as they are.
--
-- Why: the database is on the Free plan (500 MB). On the live database,
-- 2026-12-11, neither index of prediction.fixture_prediction_changes had been
-- scanned once: fixture_prediction_changes_participant_idx (6 MB) and
-- fixture_prediction_changes_fixture_idx (1.5 MB). The log's one reader,
-- supabase/queries/prediction_changes.sql, joins on prediction_id, and no
-- code or test names either index.
--
-- Both were dropped by hand in the SQL Editor before this file was written:
-- applying it there only records it. To bring them back, run the two
-- "create index" statements of 0211.
--
-- 0237 is reserved for the friend duel teams (tmd01).
--
-- Apply BEFORE pushing (migration-drift). Safe to re-run.
-- ============================================================================

begin;

drop index if exists prediction.fixture_prediction_changes_participant_idx;
drop index if exists prediction.fixture_prediction_changes_fixture_idx;

insert into ops.applied_migrations (version)
values ('0238_drop_prediction_change_indexes')
on conflict (version) do nothing;

commit;

-- Verification (read-only):
-- select version from ops.applied_migrations
--  where version = '0238_drop_prediction_change_indexes';             -- 1 row
-- select count(*) from pg_indexes
--  where indexname in ('fixture_prediction_changes_participant_idx',
--                      'fixture_prediction_changes_fixture_idx');     -- 0
