-- ============================================================================
-- Migration 0246: the owners' switch of the daily group duels
-- (sqd08g1, docs/handoff/two-leg-duels-plan.md, section 6b)
--
-- ADDITIVE ONLY. Widens the key check of ops.owner_switches from its latest
-- shape (0241) and adds one row, OFF. No other row is written or changed.
-- A re-run leaves a switch the owner has since turned on as it is.
--
-- Apply AFTER 0245 and BEFORE deploying the server that reads the switch
-- (sqd08g2). A server that knows the switch reads it as off while it has no
-- row.
-- ============================================================================

begin;

alter table ops.owner_switches
  drop constraint if exists owner_switches_key_check;
alter table ops.owner_switches
  add constraint owner_switches_key_check
  check (switch_key in (
    'crowning', 'predictions', 'chat',
    'h2h_rounds', 'h2h_cup', 'h2h_cup_crowning',
    'week_crowning', 'friend_duels', 'group_duels'
  ));

insert into ops.owner_switches (switch_key, is_on)
values ('group_duels', false)
on conflict (switch_key) do nothing;

insert into ops.applied_migrations (version)
values ('0246_group_duels_switch')
on conflict (version) do nothing;

commit;

-- Verification (read-only):
-- select version from ops.applied_migrations
--  where version = '0246_group_duels_switch';                      -- 1 row
-- select is_on from ops.owner_switches
--  where switch_key = 'group_duels';                               -- false
