-- ============================================================================
-- Migration 0255: the share of players a switch is open to (rdm07a, R08a)
--
-- ADDITIVE ONLY. One column on ops.owner_switches, 100 on every row, so every
-- switch behaves as before. No row is written or removed.
--
-- is_on stays the stop for everyone; rollout_percent narrows an open switch to
-- a fixed slice of players. A re-run keeps a share already set.
--
-- Apply AFTER 0254 and BEFORE deploying the server.
-- ============================================================================

begin;

alter table ops.owner_switches
  add column if not exists rollout_percent smallint not null default 100;
alter table ops.owner_switches
  drop constraint if exists owner_switches_rollout_range;
alter table ops.owner_switches
  add constraint owner_switches_rollout_range
  check (rollout_percent between 0 and 100);

insert into ops.applied_migrations (version)
values ('0255_owner_switch_rollout')
on conflict (version) do nothing;

commit;

-- Verification (read-only):
-- select switch_key, is_on, rollout_percent from ops.owner_switches;  -- 100
