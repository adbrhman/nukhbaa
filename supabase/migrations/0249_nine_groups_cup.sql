-- ============================================================================
-- Migration 0249: nine elite groups from January 2027 (NK440)
--
-- ADDITIVE ONLY. Widens one check of 0227: a cup qualifier may come from
-- group 9. Every row the old check admitted still passes. Safe to re-run.
-- ============================================================================

begin;

alter table gamification.h2h_cup_entries
  drop constraint if exists h2h_cup_entries_group_range;
alter table gamification.h2h_cup_entries
  add constraint h2h_cup_entries_group_range
  check (group_number between 1 and 9);

insert into ops.applied_migrations (version)
values ('0249_nine_groups_cup')
on conflict (version) do nothing;

commit;
