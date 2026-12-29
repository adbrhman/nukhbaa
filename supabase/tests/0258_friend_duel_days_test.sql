-- End-to-end test for migration 0258: the friend duel rooms' own round days.
-- A day is kept once, its list holds known fixtures only, the release has one
-- row, the tables are server-only, and the migration recorded itself. Rolled
-- back at the end, so it can run any number of times on the same database.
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

-- 'none' when [stmt] runs; otherwise 'SQLSTATE/constraint' of the refusal.
create function pg_temp.refusal(stmt text) returns text
language plpgsql as $$
declare
  v_state text;
  v_constraint text;
begin
  execute stmt;
  return 'none';
exception when others then
  get stacked diagnostics v_state = returned_sqlstate,
                          v_constraint = constraint_name;
  return v_state || '/' || coalesce(v_constraint, '');
end $$;

insert into competition.fixture_schedules
  (fixture_id, home_team, away_team, kickoff_at)
values ('00000000-0258-4000-8258-000000000001', 'Home 258', 'Away 258',
        '2099-06-01 18:00Z');
insert into gamification.friend_duel_days (day) values ('2099-06-01');
insert into gamification.friend_duel_day_fixtures (day, fixture_id)
values ('2099-06-01', '00000000-0258-4000-8258-000000000001');

select pg_temp.check(
  pg_temp.refusal($s$insert into gamification.friend_duel_days (day)
    values ('2099-06-01')$s$) = '23505/friend_duel_days_pkey',
  'a day is kept once');
select pg_temp.check(
  pg_temp.refusal($s$insert into gamification.friend_duel_day_fixtures
    values ('2099-06-02', '00000000-0258-4000-8258-000000000001')$s$)
    = '23503/friend_duel_day_fixtures_day_fkey',
  'a list belongs to a kept day');
select pg_temp.check(
  pg_temp.refusal($s$insert into gamification.friend_duel_calendar (only_row)
    values (false)$s$) = '23514/friend_duel_calendar_one_row',
  'the release has one row');
select pg_temp.check(
  (select count(*) from gamification.friend_duel_calendar) = 1,
  'the release is written');

select pg_temp.check(
  (select bool_and(c.relrowsecurity)
     from pg_class c
    where c.oid in ('gamification.friend_duel_calendar'::regclass,
                    'gamification.friend_duel_days'::regclass,
                    'gamification.friend_duel_day_fixtures'::regclass)),
  'row level security is on');
select pg_temp.check(
  not has_table_privilege('authenticated',
                          'gamification.friend_duel_days', 'select')
  and not has_table_privilege('anon',
                              'gamification.friend_duel_day_fixtures',
                              'select'),
  'the tables are server-only');
select pg_temp.check(
  exists (select 1 from ops.applied_migrations
           where version = '0258_friend_duel_days'),
  'the migration recorded itself');

rollback;
