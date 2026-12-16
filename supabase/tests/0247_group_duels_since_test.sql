-- End-to-end test for migration 0247 (NKsqd10a): the column duels_since exists
-- as a nullable timestamptz, a group made the way the server makes it today
-- (its INSERT does not name the column) has no value, a value can be written
-- and read back, and the migration recorded itself. Rolled back at the end.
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
  (select data_type = 'timestamp with time zone' and is_nullable = 'YES'
     from information_schema.columns
    where table_schema = 'group' and table_name = 'groups'
      and column_name = 'duels_since'),
  'duels_since is a nullable timestamptz');

do $$
declare
  owner uuid := gen_random_uuid();
  g_old uuid := gen_random_uuid();
  g_new uuid := gen_random_uuid();
  moment timestamptz := '2026-12-20 10:30:00+00';
begin
  insert into auth.users (id, email, email_confirmed_at)
    values (owner, 'g247@t.io', now());
  insert into identity.users (id, email, display_name)
    values (owner, 'g247@t.io', 'Owner 247');

  -- The statement PostgresGroupRepository runs today: no duels_since column.
  insert into "group".groups (id, owner_id, name, invite_code)
    values (g_old, owner, 'Old way', 'ABCD23EFGH');
  perform pg_temp.check(
    (select duels_since is null from "group".groups where id = g_old),
    'a group made as before has no duels_since');

  insert into "group".groups (id, owner_id, name, invite_code, system)
    values (g_new, owner, 'Changed', 'JKLM45NPQR', 'monthly');
  -- The change the adapter will write (sqd10d): system and moment together.
  update "group".groups
     set system = 'duels', duels_since = moment
   where id = g_new;
  perform pg_temp.check(
    (select system = 'duels' and duels_since = moment
       from "group".groups where id = g_new),
    'system and duels_since are written together');
  perform pg_temp.check(
    (select duels_since is null from "group".groups where id = g_old),
    'the other group is untouched');
end $$;

select pg_temp.check(
  (select count(*) = 1 from ops.applied_migrations
    where version = '0247_group_duels_since'),
  'the migration recorded itself');

rollback;
