-- ============================================================================
-- Migration 0234: the record of every change to the Play minimum build
-- (sec02b, admin permissions plan R1, owner decision d1, 2026-12-07)
--
-- ADDITIVE ONLY. One new table, append-only, and its guard function; no
-- existing table, row or function is changed or removed.
--
-- Why: `ops.app_update_policy` (0113, 0206) holds ONE row, and every write
-- replaces `min_play_build_number`, keeping only who wrote last and when
-- (`updated_by`, `updated_at`). Nothing records which numbers were set
-- before. A floor above the newest build Google Play really serves holds
-- every Play player behind an update the store cannot give, and today it
-- would leave no trace of the value that did it or of the one it replaced.
-- This table is where the next batches (sec02c, sec02d) write each change,
-- which from then on only an owner seat may make, with a reason.
--
-- One row per change, never altered afterwards:
--   * previous_build -- the Play minimum before the change; null when none
--                       was set.
--   * new_build      -- the Play minimum after it; null when the change
--                       cleared it. Either figure, when present, is a build
--                       number (above 0), as in the policy table (0206).
--   * changed_by     -- the account that made the change.
--   * changed_at     -- when.
--   * reason         -- why, 1 to 200 characters that are not all blanks
--                       (the bound of an owner's reason for reading a
--                       player's predictions, SupportPeekPredictions).
-- Setting the same number again, or clearing a minimum that was not set,
-- is still a change: both figures may be equal, or both null.
--
-- An account that has changes is not deleted (on delete restrict), as with
-- the admins' activity log (0224) and the corrections of running scores
-- (0232).
--
-- Server-only, like 0224 and 0232: RLS on, nothing granted to anon or
-- authenticated. Nothing reads or writes this table yet: apply it BEFORE
-- deploying the server that will (sec02c). Safe to re-run.
-- ============================================================================

begin;

create table if not exists ops.play_min_build_changes (
  id             bigint      generated always as identity primary key,
  previous_build integer,
  new_build      integer,
  changed_by     uuid        not null
    constraint play_min_build_changes_changed_by_fkey
      references identity.users (id) on delete restrict,
  changed_at     timestamptz not null default now(),
  reason         text        not null,
  constraint play_min_build_changes_previous_positive
    check (previous_build is null or previous_build > 0),
  constraint play_min_build_changes_new_positive
    check (new_build is null or new_build > 0),
  constraint play_min_build_changes_reason_check
    check (btrim(reason) <> '' and char_length(reason) <= 200)
);

comment on table ops.play_min_build_changes is
  'Every change to the Google Play minimum build (0234): one row per change '
  'with the previous and the new figure, who, when and why; append-only. '
  'Server-only.';

create or replace function ops.reject_play_min_build_change_mutation()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception
    'ops.play_min_build_changes is append-only: % is forbidden',
    tg_op
    using errcode = 'check_violation';
end;
$$;

drop trigger if exists play_min_build_changes_reject_mutation
  on ops.play_min_build_changes;
create trigger play_min_build_changes_reject_mutation
  before update or delete on ops.play_min_build_changes
  for each row
  execute function ops.reject_play_min_build_change_mutation();

alter table ops.play_min_build_changes enable row level security;
revoke all on ops.play_min_build_changes from anon, authenticated;
revoke all on function ops.reject_play_min_build_change_mutation()
  from public, anon, authenticated;

insert into ops.applied_migrations (version)
values ('0234_play_min_build_changes')
on conflict (version) do nothing;

commit;

-- Verification (read-only):
-- select version from ops.applied_migrations
--  where version = '0234_play_min_build_changes';                 -- 1 row
-- select count(*) from ops.play_min_build_changes;                -- 0 before use
-- select relrowsecurity from pg_class
--  where oid = 'ops.play_min_build_changes'::regclass;            -- true
