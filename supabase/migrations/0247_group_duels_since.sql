-- ============================================================================
-- Migration 0247: the day a group became a duels group (sqd10a,
-- docs/handoff/group-system-change-plan.md)
--
-- ADDITIVE ONLY. Adds one nullable column to "group".groups: the moment the
-- owner changed the group's system to 'duels'. Every group that exists today
-- has no value (null): a group made as 'duels' from the start, and a group
-- that is not 'duels', keep the first-day rule they have now. Nothing reads
-- or writes the column yet: the domain, the application, the server and the
-- app come after it (sqd10b onwards).
--
-- Why a column. The first duel day of a group is worked out from the join of
-- its sixth member (GroupDuelSchedulePolicy.firstDay). A group that already
-- exists and is changed to 'duels' would be settled for days that are long
-- past. The owner decided (2026-12-16) that its duels start on the day after
-- the change, Riyadh time, with no past day settled; the column keeps that
-- moment.
--
-- No constraint is added: the rules (the owner only, never back from 'duels',
-- six members at least, the value never cleared once written) belong to the
-- application and the adapter (sqd10b to sqd10d). No existing row is changed.
--
-- Apply BEFORE deploying the server that reads the column (sqd10e).
-- Marker: NKsqd10a
-- ============================================================================

begin;

alter table "group".groups
  add column if not exists duels_since timestamptz;

comment on column "group".groups.duels_since is
  'The moment the owner changed the group to the duels system, null for a '
  'group that never was changed (made as duels, or not duels). The first '
  'duel day is the Riyadh day after it. Added by 0247.';

insert into ops.applied_migrations (version)
values ('0247_group_duels_since')
on conflict (version) do nothing;

commit;

-- Verification (read-only):
-- select version from ops.applied_migrations
--  where version = '0247_group_duels_since';                          -- 1 row
-- select count(*) from "group".groups where duels_since is not null;  -- 0
