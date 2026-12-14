-- End-to-end test for migration 0243: a group made the way the server makes it
-- today (its INSERT does not name the column) is monthly, the four systems are
-- accepted, an unknown or empty system is refused, and the migration recorded
-- itself. Rolled back at the end.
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

do $$
declare
  owner uuid := gen_random_uuid();
  g_old uuid := gen_random_uuid();
  g_week uuid := gen_random_uuid();
  g_day uuid := gen_random_uuid();
  g_duel uuid := gen_random_uuid();
  g_month uuid := gen_random_uuid();
begin
  insert into auth.users (id, email, email_confirmed_at)
    values (owner, 'g243@t.io', now());
  insert into identity.users (id, email, display_name)
    values (owner, 'g243@t.io', 'Owner 243');

  -- The statement PostgresGroupRepository runs today: no system column.
  insert into "group".groups (id, owner_id, name, invite_code)
    values (g_old, owner, 'Old way', 'ABCD23EFGH');
  perform pg_temp.check(
    (select system from "group".groups where id = g_old) = 'monthly',
    'a group made as before is monthly');

  insert into "group".groups (id, owner_id, name, invite_code, system)
    values (g_week, owner, 'Weekly', 'JKLM45NPQR', 'weekly');
  insert into "group".groups (id, owner_id, name, invite_code, system)
    values (g_day, owner, 'Daily', 'STUV67WXYZ', 'daily');
  insert into "group".groups (id, owner_id, name, invite_code, system)
    values (g_duel, owner, 'Duels', 'BCDF89GHJK', 'duels');
  insert into "group".groups (id, owner_id, name, invite_code, system)
    values (g_month, owner, 'Monthly', 'KMNP23QRST', 'monthly');
  perform pg_temp.check(
    (select count(distinct system) from "group".groups
      where id in (g_old, g_week, g_day, g_duel, g_month)) = 4,
    'the four systems are accepted');

  begin
    insert into "group".groups (id, owner_id, name, invite_code, system)
      values (gen_random_uuid(), owner, 'Bad', 'WXYZ23ABCD', 'yearly');
    perform pg_temp.check(false, 'an unknown system is refused');
  exception when check_violation then
    perform pg_temp.check(true, 'an unknown system is refused');
  end;

  begin
    insert into "group".groups (id, owner_id, name, invite_code, system)
      values (gen_random_uuid(), owner, 'Empty', 'EFGH45JKLM', '');
    perform pg_temp.check(false, 'an empty system is refused');
  exception when check_violation then
    perform pg_temp.check(true, 'an empty system is refused');
  end;

  begin
    insert into "group".groups (id, owner_id, name, invite_code, system)
      values (gen_random_uuid(), owner, 'Null', 'NPQR67STUV', null);
    perform pg_temp.check(false, 'a null system is refused');
  exception when not_null_violation then
    perform pg_temp.check(true, 'a null system is refused');
  end;

  begin
    update "group".groups set system = 'yearly' where id = g_old;
    perform pg_temp.check(false, 'an update to an unknown system is refused');
  exception when check_violation then
    perform pg_temp.check(true, 'an update to an unknown system is refused');
  end;
end $$;

select pg_temp.check(
  (select count(*) = 1 from ops.applied_migrations
    where version = '0243_group_system'),
  'the migration recorded itself');

rollback;
