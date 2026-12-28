-- End-to-end test for migration 0255: every switch is open to everyone, a
-- share outside 0..100 is refused, the server's upsert keeps the share and the
-- migration recorded itself. Rolled back at the end.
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
  (select bool_and(rollout_percent = 100) from ops.owner_switches),
  'every switch starts open to everyone');

update ops.owner_switches set rollout_percent = 25
 where switch_key = 'friend_duels';

-- The adapter's upsert (PostgresOwnerSwitches.set).
insert into ops.owner_switches (switch_key, is_on, reason, changed_by, changed_at)
values ('friend_duels', true, 'open', null, now())
on conflict (switch_key) do update
set is_on = excluded.is_on,
    reason = excluded.reason,
    changed_by = excluded.changed_by,
    changed_at = excluded.changed_at;

select pg_temp.check(
  (select rollout_percent = 25 from ops.owner_switches
    where switch_key = 'friend_duels'),
  'turning a switch keeps its share');

do $$
begin
  update ops.owner_switches set rollout_percent = 101
   where switch_key = 'friend_duels';
  raise exception 'FAILED: a share above 100 was accepted';
exception when check_violation then
  raise notice 'ok - a share above 100 is refused';
end $$;

select pg_temp.check(
  (select count(*) = 1 from ops.applied_migrations
    where version = '0255_owner_switch_rollout'),
  'the migration recorded itself');

rollback;
