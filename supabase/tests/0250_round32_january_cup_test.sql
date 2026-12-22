-- Migration 0250 (the bracket of 32 of January 2027): sixteen cup groups,
-- sixteen slots and five cup days in order; December keeps four. Uses the
-- statements of 0190's test (the adapter's SQL, text for text). Rolled back
-- at the end.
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

-- A statement that must be refused with constraint [name] (any refusal
-- when [name] is null).
create function pg_temp.refused(stmt text, name text, label text)
returns void language plpgsql as $$
declare
  v_name text;
begin
  begin
    execute stmt;
  exception when others then
    get stacked diagnostics v_name = constraint_name;
    perform pg_temp.check(name is null or v_name = name, label || ' (' || coalesce(v_name, sqlerrm) || ')');
    return;
  end;
  raise exception 'FAILED: % (not refused)', label;
end $$;

-- enterSql
PREPARE cup_enter(date, smallint, uuid, smallint, integer, integer, integer) AS
INSERT INTO gamification.h2h_cup_entries
  (month_start, place, user_id, group_number, league_points, points_for,
   exact_count)
VALUES ($1::date, $2::smallint, $3::uuid,
        $4::smallint, $5::integer,
        $6::integer, $7::integer)
ON CONFLICT DO NOTHING;

-- stageSql
PREPARE cup_stage(uuid, date, smallint, text, smallint, date, smallint) AS
INSERT INTO gamification.h2h_cup_stages
  (id, month_start, place, stage, attempt, day, fixture_count)
VALUES ($1::uuid, $2::date, $3::smallint, $4, $5::smallint,
        $6::date, $7::smallint);

-- pairSql
PREPARE cup_pair(uuid, smallint, uuid, uuid) AS
INSERT INTO gamification.h2h_cup_pairs (stage_id, slot, home_user, away_user)
VALUES ($1::uuid, $2::smallint, $3::uuid, $4::uuid);

insert into auth.users (id, email, email_confirmed_at)
select ('00000000-0250-4000-8250-' || lpad(i::text, 12, '0'))::uuid, 'c' || i || '@t.io', now()
from generate_series(1, 2) i;
insert into identity.users (id, email, display_name)
select ('00000000-0250-4000-8250-' || lpad(i::text, 12, '0'))::uuid, 'c' || i || '@t.io', 'C ' || i
from generate_series(1, 2) i;

insert into gamification.h2h_months (month_start, is_pilot, seated_count)
values ('2027-01-01', false, 192);
insert into gamification.h2h_rounds (id, month_start, round_no, day, fixture_count)
select ('c2500000-0000-4000-8000-0000000001' || lpad(n::text, 2, '0'))::uuid,
       '2027-01-01', n, ('2027-01-01'::date + (n - 1)), 6
from generate_series(1, 19) n;

select pg_temp.check(
  (select count(*) from ops.applied_migrations
    where version = '0250_round32_january_cup') = 1,
  '0250 is recorded');
select pg_temp.check(
  (select array_agg(gamification.h2h_cup_bracket_day(s, date '2027-01-01') order by o)
     from unnest(array['round32', 'round16', 'quarter', 'semi', 'final']) with ordinality as t(s, o))
    = array[1, 2, 3, 4, 5]::smallint[],
  'January has five days');
select pg_temp.check(
  gamification.h2h_cup_bracket_day('round16', date '2026-12-01') = 1
  and gamification.h2h_cup_bracket_day('final', date '2026-12-01') = 4,
  'December keeps its days');

execute cup_enter('2027-01-01', 1, '00000000-0250-4000-8250-000000000001', 16, 1, 1, 1);
select pg_temp.refused($q$execute cup_enter('2027-01-01', 2, '00000000-0250-4000-8250-000000000002', 17, 1, 1, 1)$q$,
  'h2h_cup_entries_group_range', 'group 17 is not a cup group');

execute cup_stage('c2500000-0000-4000-8000-0000000005a1', '2027-01-01', 1, 'round32', 1, '2027-01-20', 0);
execute cup_stage('c2500000-0000-4000-8000-0000000005a2', '2027-01-01', 1, 'round16', 1, '2027-01-21', 0);
execute cup_stage('c2500000-0000-4000-8000-0000000005a3', '2027-01-01', 1, 'quarter', 1, '2027-01-22', 0);
execute cup_stage('c2500000-0000-4000-8000-0000000005a4', '2027-01-01', 1, 'semi', 1, '2027-01-23', 0);
execute cup_stage('c2500000-0000-4000-8000-0000000005a5', '2027-01-01', 1, 'final', 1, '2027-01-24', 0);
select pg_temp.check(
  (select string_agg(stage, ',' order by day) from gamification.h2h_cup_stages
    where month_start = '2027-01-01') = 'round32,round16,quarter,semi,final',
  'five rounds in order');
select pg_temp.refused($q$execute cup_stage('c2500000-0000-4000-8000-0000000005a6', '2027-01-01', 1, 'round16', 2, '2027-01-25', 0)$q$,
  'h2h_cup_stages_in_order', 'an earlier round after the final is refused');

execute cup_pair('c2500000-0000-4000-8000-0000000005a1', 16, '00000000-0250-4000-8250-000000000001', '00000000-0250-4000-8250-000000000002');
select pg_temp.refused($q$execute cup_pair('c2500000-0000-4000-8000-0000000005a1', 17, '00000000-0250-4000-8250-000000000001', '00000000-0250-4000-8250-000000000002')$q$,
  'h2h_cup_pairs_slot_range', 'a seventeenth slot is refused');

rollback;
