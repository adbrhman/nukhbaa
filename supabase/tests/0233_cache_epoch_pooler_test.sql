-- End-to-end test for migration 0233: a write from the pooler's session
-- ('Supavisor') leaves the cache epoch alone, like the server's own name;
-- the SQL Editor's and any other session still move it. Rolled back at the
-- end, so it can run any number of times on the same database.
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

create temp table seen (epoch bigint);
insert into seen select epoch from ops.cache_epoch where id = 1;

-- The pooler's session: what the server's writes arrive as. Statement
-- triggers fire on a statement touching no row, so no row is needed.
set local application_name = 'Supavisor';
update competition.fixture_schedules set home_team = home_team where false;
update prediction.fixture_predictions set id = id where false;
update identity.users set display_name = display_name where false;
select pg_temp.check(
  (select epoch from ops.cache_epoch) = (select epoch from seen),
  'writes through the pooler leave the epoch');

-- The server's own name still leaves it.
set local application_name = 'nukhbaa-server';
update football_data.leagues set name = name where false;
select pg_temp.check(
  (select epoch from ops.cache_epoch) = (select epoch from seen),
  'a write of the server leaves the epoch');

-- The SQL Editor's session moves it, once per statement, and names itself.
set local application_name = 'supabase/dashboard-query-editor';
update competition.fixture_schedules set home_team = home_team where false;
select pg_temp.check(
  (select epoch from ops.cache_epoch) = (select epoch from seen) + 1,
  'a write from the SQL Editor moves the epoch by one');
select pg_temp.check(
  (select source from ops.cache_epoch)
    = 'competition.fixture_schedules by supabase/dashboard-query-editor',
  'the epoch names the table and the session');

-- Only the exact name is the pooler's.
set local application_name = 'Supavisor (auth_query)';
delete from football_data.leagues where false;
select pg_temp.check(
  (select epoch from ops.cache_epoch) = (select epoch from seen) + 2,
  'another name that begins with Supavisor moves it');

-- No name at all is not the pooler either.
set local application_name = '';
delete from football_data.leagues where false;
select pg_temp.check(
  (select epoch from ops.cache_epoch) = (select epoch from seen) + 3,
  'a session without a name moves it');

select pg_temp.check(
  exists (select 1 from ops.applied_migrations
           where version = '0233_cache_epoch_pooler'),
  '0233 recorded in ops.applied_migrations');

rollback;
