-- End-to-end test of migration 0259 (the return turns of a group of 12) and
-- of PostgresH2hTurnKeeper.ensureSql through it. The PREPARE statement is the
-- adapter's SQL constant, text for text, with @name::type turned into
-- $n::type. Rolled back at the end.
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

create function pg_temp.refused_by(stmt text) returns text
language plpgsql as $$
declare
  v_constraint text;
begin
  execute stmt;
  return null;
exception when others then
  get stacked diagnostics v_constraint = constraint_name;
  return coalesce(nullif(v_constraint, ''), sqlstate);
end $$;

PREPARE turns_ensure(date) AS
INSERT INTO gamification.h2h_league_turns (league_id, turns)
SELECT l.id,
       ARRAY(
         SELECT g::smallint
         FROM generate_series(1, l.capacity - 1) AS g
         ORDER BY gen_random_uuid()
       )
FROM gamification.h2h_leagues l
WHERE l.month_start = $1::date
  AND NOT EXISTS (
    SELECT 1 FROM gamification.h2h_league_turns t WHERE t.league_id = l.id
  )
  AND NOT EXISTS (
    SELECT 1
    FROM gamification.h2h_league_members m
    JOIN gamification.h2h_rounds r ON r.month_start = l.month_start
    JOIN gamification.h2h_round_locks k ON k.round_id = r.id
    WHERE m.league_id = l.id
      AND m.joined_at <= k.locked_at
  )
ON CONFLICT (league_id) DO NOTHING
RETURNING league_id::text AS league_id;

-- December 2099 stands for any month after December 2026; December 2026 is
-- the month before the rule. 40 groups of 12 (10 divisions of 4) so that the
-- "never the 11th turn twice running" rule is exercised.
insert into gamification.h2h_months (month_start, is_pilot, seated_count) values
  ('2026-12-01', false, 0),
  ('2099-12-01', false, 0)
on conflict (month_start) do nothing;
insert into gamification.h2h_leagues (id, month_start, division, group_index, capacity)
select gen_random_uuid(), '2099-12-01', 4, n, 12
  from generate_series(0, 39) as n;
insert into gamification.h2h_leagues (id, month_start, division, group_index, capacity) values
  ('c2590000-0000-4000-8000-0000000000a1', '2099-12-01', 1, 0, 20),
  ('c2590000-0000-4000-8000-0000000000b1', '2099-12-01', 2, 0, 12),
  ('c2590000-0000-4000-8000-0000000000c1', '2026-12-01', 3, 90, 12);

execute turns_ensure('2099-12-01');
execute turns_ensure('2026-12-01');

create temp view twelve as
  select t.turns
    from gamification.h2h_league_turns t
    join gamification.h2h_leagues l on l.id = t.league_id
   where l.month_start = '2099-12-01' and l.capacity = 12;

do $$
begin
  perform pg_temp.check(
    (select count(*) = 41 and bool_and(cardinality(turns) = 19) from twelve),
    'every group of 12 gets 19 turns');
  perform pg_temp.check(
    (select bool_and((select count(distinct x) from unnest(turns[1:11]) x
                       where x between 1 and 11) = 11) from twelve),
    'rounds 1-11 meet every opponent once');
  perform pg_temp.check(
    (select bool_and((select count(distinct x) from unnest(turns[12:19]) x
                       where x between 1 and 11) = 8) from twelve),
    'rounds 12-19 meet eight different opponents');
  perform pg_temp.check(
    (select bool_and(turns[12] <> turns[11]) from twelve),
    'no opponent twice running between the legs');
  perform pg_temp.check(
    (select bool_or(turns[12:19] <> turns[1:8]) from twelve),
    'the return is drawn again, not the first leg repeated');
  perform pg_temp.check(
    (select count(distinct turns[12:19]) > 1 from twelve),
    'the groups do not share one return order');
  perform pg_temp.check(
    (select cardinality(turns) = 19 from gamification.h2h_league_turns
      where league_id = 'c2590000-0000-4000-8000-0000000000a1'),
    'a group of 20 keeps its 19 turns');
  perform pg_temp.check(
    (select cardinality(turns) = 11 from gamification.h2h_league_turns
      where league_id = 'c2590000-0000-4000-8000-0000000000c1'),
    'a month before January 2027 is untouched');
  perform pg_temp.check(
    exists (select 1 from ops.applied_migrations
             where version = '0259_h2h_return_turns'),
    '0259 records itself');
end $$;

-- A backup restored whole: its own 19 turns are kept, a bad return refused.
insert into gamification.h2h_leagues (id, month_start, division, group_index, capacity) values
  ('c2590000-0000-4000-8000-0000000000d1', '2099-12-01', 1, 1, 12),
  ('c2590000-0000-4000-8000-0000000000d2', '2099-12-01', 1, 2, 12);
do $$
begin
  perform pg_temp.check(
    pg_temp.refused_by($q$insert into gamification.h2h_league_turns (league_id, turns)
      values ('c2590000-0000-4000-8000-0000000000d1',
        array[1,2,3,4,5,6,7,8,9,10,11, 11,1,2,3,4,5,6,7]::smallint[])$q$)
      = 'h2h_league_turns_order',
    'a return opening with the 11th turn is refused');
  perform pg_temp.check(
    pg_temp.refused_by($q$insert into gamification.h2h_league_turns (league_id, turns)
      values ('c2590000-0000-4000-8000-0000000000d1',
        array[1,2,3,4,5,6,7,8,9,10,11, 1,1,2,3,4,5,6,7]::smallint[])$q$)
      = 'h2h_league_turns_order',
    'an opponent twice in the return is refused');
  insert into gamification.h2h_league_turns (league_id, turns)
  values ('c2590000-0000-4000-8000-0000000000d2',
    array[1,2,3,4,5,6,7,8,9,10,11, 8,7,6,5,4,3,2,1]::smallint[]);
  perform pg_temp.check(
    (select turns[12:19] = array[8,7,6,5,4,3,2,1]::smallint[]
       from gamification.h2h_league_turns
      where league_id = 'c2590000-0000-4000-8000-0000000000d2'),
    'a whole valid order is stored as given');
end $$;

rollback;
