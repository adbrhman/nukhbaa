-- ============================================================================
-- Migration 0243: the system of a friends group (sqd01,
-- docs/handoff/two-leg-duels-plan.md, section 6b)
--
-- ADDITIVE ONLY. Adds one column to "group".groups: the system the group's
-- members compete in. A group made before this migration, and a group made by
-- the server as it is today (its INSERT does not name the column), is
-- 'monthly', which is the one ranking a group has had until now.
--
--   monthly  the points of the month        (today's ranking)
--   weekly   the points of the week
--   daily    the points of the day
--   duels    a new opponent each day
--
-- Nothing reads the column yet: the server and the app are unchanged by this
-- migration. The explicit constraint name is part of the adapter contract, as
-- for the other group constraints (0007).
--
-- Apply BEFORE the sqd migrations and server steps that follow it.
-- ============================================================================

begin;

alter table "group".groups
  add column if not exists system text not null default 'monthly';

alter table "group".groups
  drop constraint if exists groups_system_chk;
alter table "group".groups
  add constraint groups_system_chk
  check (system in ('monthly', 'weekly', 'daily', 'duels'));

comment on column "group".groups.system is
  'The system the members compete in: monthly, weekly, daily or duels. '
  'Defaults to monthly, the only ranking a group had before 0243.';

insert into ops.applied_migrations (version)
values ('0243_group_system')
on conflict (version) do nothing;

commit;

-- Verification (read-only):
-- select version from ops.applied_migrations
--  where version = '0243_group_system';                              -- 1 row
-- select system, count(*) from "group".groups group by system;       -- monthly only
