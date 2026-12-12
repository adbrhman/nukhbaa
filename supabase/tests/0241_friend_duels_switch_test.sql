-- End-to-end test for migration 0241: the friend duels switch starts off, the
-- server's upsert turns it on, every earlier switch stays and the migration
-- recorded itself. Rolled back at the end.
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
  (select not is_on from ops.owner_switches where switch_key = 'friend_duels'),
  'the friend duels switch starts off');

select pg_temp.check(
  (select count(*) from ops.owner_switches
    where switch_key in ('crowning', 'predictions', 'chat', 'h2h_rounds',
                         'h2h_cup', 'h2h_cup_crowning', 'week_crowning')) = 7,
  'every earlier switch is still there');

-- The adapter's upsert (PostgresOwnerSwitches.set).
insert into ops.owner_switches (switch_key, is_on, reason, changed_by, changed_at)
values ('friend_duels', true, 'open', null, now())
on conflict (switch_key) do update
set is_on = excluded.is_on,
    reason = excluded.reason,
    changed_by = excluded.changed_by,
    changed_at = excluded.changed_at;

select pg_temp.check(
  (select is_on from ops.owner_switches where switch_key = 'friend_duels'),
  'turned on');

select pg_temp.check(
  (select count(*) = 1 from ops.applied_migrations
    where version = '0241_friend_duels_switch'),
  'the migration recorded itself');

rollback;
