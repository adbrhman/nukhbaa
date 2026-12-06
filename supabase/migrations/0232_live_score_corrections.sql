-- ============================================================================
-- Migration 0232: the admins' corrections of running scores (hard03a)
--
-- ADDITIVE ONLY. One new table, append-only, and its guard function; no
-- existing table, row or function is changed or removed.
--
-- Why (owner decision d2, 2026-12-06): an admin's correction of a running
-- score (a goal ruled out by VAR that the provider still counts, Paris FC -
-- Rennes 2026-10-18) lives only in the server's memory
-- (InMemoryLiveScoreCorrections): it is forgotten after 30 hours and at every
-- restart, and nothing records that a match was ever corrected. This table is
-- where the next batch (hard03b) will write each correction, so that a
-- correction survives a deploy and the share of recorded matches that an
-- admin had to correct can be measured (hard03c).
--
-- One row per admin action, never changed afterwards:
--   * action 'set'   -- the admin says the score stands home_goals-away_goals
--                       while the provider reported base_home_goals-
--                       base_away_goals (the figure LiveScoreCorrection.applyTo
--                       compares the provider's later figures with);
--   * action 'clear' -- the admin took the correction back; the four goal
--                       columns are null.
-- The standing correction of a fixture is its latest row (highest id) when
-- that row is a 'set'. A set that is later cleared, or set again, keeps every
-- earlier row: the log is the record, not the current state.
--
-- Goals: 0 to 99 on the corrected score (the bound of a recorded result,
-- FixtureResult / FixtureScorePrediction.maxGoals); the provider's figure is
-- only required to be non-negative, so an odd provider figure never makes an
-- admin's correction fail.
--
-- A fixture or an account that has corrections is not deleted (on delete
-- restrict), as with the admins' activity log (0224) and the h2h tables.
--
-- Server-only, like 0224 and 0179: RLS on, nothing granted to anon or
-- authenticated. Nothing reads or writes this table yet: apply it BEFORE
-- deploying the server that will (hard03b). Safe to re-run.
-- ============================================================================

begin;

create table if not exists football_data.live_score_corrections (
  id              bigint      generated always as identity primary key,
  fixture_id      uuid        not null
    constraint live_score_corrections_fixture_fkey
      references competition.fixture_schedules (fixture_id) on delete restrict,
  action          text        not null,
  home_goals      integer,
  away_goals      integer,
  base_home_goals integer,
  base_away_goals integer,
  corrected_by    uuid        not null
    constraint live_score_corrections_corrected_by_fkey
      references identity.users (id) on delete restrict,
  corrected_at    timestamptz not null default now(),
  constraint live_score_corrections_action_check
    check (action in ('set', 'clear')),
  -- 'set' carries all four figures, 'clear' carries none.
  constraint live_score_corrections_shape_check
    check (
      (home_goals is not null) = (action = 'set')
      and (away_goals is not null) = (action = 'set')
      and (base_home_goals is not null) = (action = 'set')
      and (base_away_goals is not null) = (action = 'set')
    ),
  constraint live_score_corrections_goals_range
    check (home_goals between 0 and 99 and away_goals between 0 and 99),
  constraint live_score_corrections_base_range
    check (base_home_goals >= 0 and base_away_goals >= 0)
);

comment on table football_data.live_score_corrections is
  'Every correction an admin made to a running score, or took back (0232): '
  'one row per action, append-only. The standing correction of a fixture is '
  'its latest row when that row is a set. Server-only.';

-- The standing correction of each fixture (latest row per fixture), read when
-- the server starts.
create index if not exists live_score_corrections_fixture_idx
  on football_data.live_score_corrections (fixture_id, id desc);

-- The corrections of the last 30 days, for the share of matches corrected.
create index if not exists live_score_corrections_at_idx
  on football_data.live_score_corrections (corrected_at desc, id desc);

create or replace function football_data.reject_live_score_correction_mutation()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception
    'football_data.live_score_corrections is append-only: % is forbidden',
    tg_op
    using errcode = 'check_violation';
end;
$$;

drop trigger if exists live_score_corrections_reject_mutation
  on football_data.live_score_corrections;
create trigger live_score_corrections_reject_mutation
  before update or delete on football_data.live_score_corrections
  for each row
  execute function football_data.reject_live_score_correction_mutation();

alter table football_data.live_score_corrections enable row level security;
revoke all on football_data.live_score_corrections from anon, authenticated;
revoke all on function football_data.reject_live_score_correction_mutation()
  from public, anon, authenticated;

insert into ops.applied_migrations (version)
values ('0232_live_score_corrections')
on conflict (version) do nothing;

commit;

-- Verification (read-only):
-- select version from ops.applied_migrations
--  where version = '0232_live_score_corrections';                -- 1 row
-- select count(*) from football_data.live_score_corrections;      -- 0 before use
-- select relrowsecurity from pg_class
--  where oid = 'football_data.live_score_corrections'::regclass;  -- true
