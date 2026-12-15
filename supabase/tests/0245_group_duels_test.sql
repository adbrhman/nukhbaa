-- End-to-end test for migration 0245: the daily duels of a duels group.
-- A cycle belongs to a group that plays duels, in order, after the one before
-- it is complete; the roster holds members of the group and is frozen once the
-- cycle has a day; a day goes to the current cycle, in order, with at least 6
-- members, not in the future, once per Riyadh day, with the next number of
-- its cycle (a cancelled day takes none) and a resting member exactly when
-- the roster is odd; a cycle holds n - 1 settled days for an even roster and
-- n for an odd one; pairs belong to a settled day written in the same
-- transaction, join two members of the roster, a member meets one opponent
-- per day and never on the day he rests, two members meet once per cycle, and
-- the result agrees with the points; nothing is changed after it is written
-- and rows leave only with their group; the four tables are server-only; the
-- migration recorded itself. Rolled back at the end, so it can run any number
-- of times on the same database.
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

-- 'none' when [stmt] runs; otherwise 'SQLSTATE/constraint' of the refusal, so
-- a typo in a statement cannot pass as the refusal under test.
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

-- Players, groups, cycles and days of this test, by number.
create function pg_temp.u(n integer) returns uuid
language sql immutable as $$
  select ('00000000-0245-4000-8251-' || lpad(n::text, 12, '0'))::uuid
$$;
create function pg_temp.g(n integer) returns uuid
language sql immutable as $$
  select ('00000000-0245-4000-8252-' || lpad(n::text, 12, '0'))::uuid
$$;
create function pg_temp.c(n integer) returns uuid
language sql immutable as $$
  select ('00000000-0245-4000-8253-' || lpad(n::text, 12, '0'))::uuid
$$;
create function pg_temp.y(n integer) returns uuid
language sql immutable as $$
  select ('00000000-0245-4000-8254-' || lpad(n::text, 12, '0'))::uuid
$$;

-- Today in Riyadh, the day the migration's guards count from.
create function pg_temp.today() returns date
language sql stable as $$
  select (now() at time zone 'Asia/Riyadh')::date
$$;

-- Makes cycle [c] of group [g], numbered [no], beginning [ago] days ago.
create function pg_temp.mkcycle(c integer, g integer, no integer, ago integer)
returns text language sql as $$
  select pg_temp.refusal(format(
    'insert into "group".group_duel_cycles (id, group_id, cycle_no, starts_on)
     values (pg_temp.c(%s), pg_temp.g(%s), %s, pg_temp.today() - %s)',
    c, g, no, ago))
$$;

-- Puts player [u] in the roster of cycle [c].
create function pg_temp.mkmember(c integer, u integer) returns text
language sql as $$
  select pg_temp.refusal(format(
    'insert into "group".group_duel_members (cycle_id, user_id)
     values (pg_temp.c(%s), pg_temp.u(%s))', c, u))
$$;

-- Writes day [y] of group [g] and cycle [c], [ago] days ago, with status [st],
-- number [n] and resting player [rest] (null for none). [closed_ago] says how
-- long ago the day is said to have been closed ('0 hours' is this
-- transaction's own now()).
create function pg_temp.mkday(y integer, g integer, c integer, ago integer,
                              st text, n integer, rest integer default null,
                              closed_ago text default '0 hours')
returns text language sql as $$
  select pg_temp.refusal(format(
    'insert into "group".group_duel_days
       (id, group_id, cycle_id, day, status, day_no, resting_user_id,
        closed_at)
     values (pg_temp.y(%s), pg_temp.g(%s), pg_temp.c(%s),
             pg_temp.today() - %s, %L, %s, %s, now() - %L::interval)',
    y, g, c, ago, st,
    coalesce(n::text, 'null'),
    coalesce('pg_temp.u(' || rest || ')', 'null'),
    closed_ago))
$$;

-- Writes the pair of players [a] and [b] on day [y] of cycle [c].
create function pg_temp.mkpair(y integer, c integer, a integer, b integer,
                               pa integer, pb integer, res text)
returns text language sql as $$
  select pg_temp.refusal(format(
    'insert into "group".group_duel_pairs
       (day_id, cycle_id, first_user_id, second_user_id, first_points,
        second_points, result)
     values (pg_temp.y(%s), pg_temp.c(%s), pg_temp.u(%s), pg_temp.u(%s),
             %s, %s, %L)', y, c, a, b, pa, pb, res))
$$;

-- Players 1 to 10. Group 1 (duels) has players 1 to 9, group 2 (duels) has 1
-- to 7, group 3 (monthly) has 1, group 4 (duels) has 1 to 5, group 5 (duels)
-- has 1. Player 10 is in no group.
insert into auth.users (id, email, email_confirmed_at)
select pg_temp.u(i), 'gd' || i || '@t.io', now()
  from generate_series(1, 10) as i;
insert into identity.users (id, email, display_name)
select pg_temp.u(i), 'gd' || i || '@t.io', 'Player ' || i
  from generate_series(1, 10) as i;

insert into "group".groups (id, owner_id, name, invite_code, system)
values (pg_temp.g(1), pg_temp.u(1), 'Group One', 'GD245AAAAA', 'duels'),
       (pg_temp.g(2), pg_temp.u(1), 'Group Two', 'GD245BBBBB', 'duels'),
       (pg_temp.g(3), pg_temp.u(1), 'Group Three', 'GD245CCCCC', 'monthly'),
       (pg_temp.g(4), pg_temp.u(1), 'Group Four', 'GD245DDDDD', 'duels'),
       (pg_temp.g(5), pg_temp.u(1), 'Group Five', 'GD245EEEEE', 'duels');
insert into "group".group_memberships (id, group_id, user_id, role)
select gen_random_uuid(), pg_temp.g(1), pg_temp.u(i),
       (case when i = 1 then 'owner' else 'member' end)::"group".group_role
  from generate_series(1, 9) as i;
insert into "group".group_memberships (id, group_id, user_id, role)
select gen_random_uuid(), pg_temp.g(2), pg_temp.u(i),
       (case when i = 1 then 'owner' else 'member' end)::"group".group_role
  from generate_series(1, 7) as i;
insert into "group".group_memberships (id, group_id, user_id, role)
select gen_random_uuid(), pg_temp.g(4), pg_temp.u(i),
       (case when i = 1 then 'owner' else 'member' end)::"group".group_role
  from generate_series(1, 5) as i;
insert into "group".group_memberships (id, group_id, user_id, role)
values (gen_random_uuid(), pg_temp.g(3), pg_temp.u(1), 'owner'),
       (gen_random_uuid(), pg_temp.g(5), pg_temp.u(1), 'owner');

-- ---------------------------------------------------------------------------
-- The cycles
-- ---------------------------------------------------------------------------
select pg_temp.check(
  pg_temp.mkcycle(3, 3, 1, 3) = '23514/group_duel_cycles_duels_system',
  'a monthly group has no duel cycle');

select pg_temp.check(
  pg_temp.mkcycle(5, 5, 1, -1) = '23514/group_duel_cycles_not_future',
  'a cycle does not begin in the future');

select pg_temp.check(
  pg_temp.mkcycle(1, 1, 2, 30) = '23514/group_duel_cycles_in_order',
  'the first cycle of a group is number 1');

select pg_temp.check(pg_temp.mkcycle(1, 1, 1, 30) = 'none',
  'cycle 1 of group 1 is made');

select pg_temp.check(
  pg_temp.mkcycle(90, 1, 3, 29) = '23514/group_duel_cycles_in_order',
  'cycles follow each other: 3 does not come after 1');

-- ---------------------------------------------------------------------------
-- The roster of cycle 1: players 1 to 8 (player 9 is in the group, not in
-- the cycle; player 10 is in no group)
-- ---------------------------------------------------------------------------
select pg_temp.check(
  pg_temp.mkmember(1, 10) = '23514/group_duel_members_of_group',
  'a player who is not in the group is not in the roster');

do $$
declare
  i integer;
begin
  for i in 1..8 loop
    perform pg_temp.check(pg_temp.mkmember(1, i) = 'none',
      'player ' || i || ' joins the roster of cycle 1');
  end loop;
end $$;

select pg_temp.check(
  pg_temp.mkmember(1, 3) = '23505/group_duel_members_pkey',
  'a player is in a roster once');

-- ---------------------------------------------------------------------------
-- Making days in cycle 1 (8 members: 7 settled days, nobody rests)
-- ---------------------------------------------------------------------------
select pg_temp.check(
  pg_temp.mkday(90, 1, 1, 31, 'settled', 0)
    = '23514/group_duel_days_after_cycle_start',
  'a day is not before its cycle begins');

select pg_temp.check(
  pg_temp.mkday(90, 1, 1, -1, 'settled', 0)
    = '23514/group_duel_days_not_future',
  'a day is not decided before it has come');

select pg_temp.check(
  pg_temp.mkday(90, 1, 1, 20, 'settled', 1)
    = '23514/group_duel_days_in_sequence',
  'the first settled day is number 0');

select pg_temp.check(
  pg_temp.mkday(90, 1, 1, 20, 'settled', null)
    = '23514/group_duel_days_in_sequence',
  'a settled day has a number');

select pg_temp.check(
  pg_temp.mkday(90, 1, 1, 20, 'settled', 0, 1)
    = '23514/group_duel_days_rest_odd_only',
  'nobody rests when the roster is even');

select pg_temp.check(
  pg_temp.mkday(90, 1, 1, 20, 'bogus', null)
    = '23514/group_duel_days_status_chk',
  'a day is settled or cancelled');

select pg_temp.check(
  pg_temp.mkday(90, 1, 1, 20, 'cancelled', 0)
    = '23514/group_duel_days_day_no_chk',
  'a cancelled day takes no number');

select pg_temp.check(
  pg_temp.mkday(90, 1, 1, 20, 'cancelled', null, 1)
    = '23514/group_duel_days_resting_chk',
  'a cancelled day has nobody resting');

select pg_temp.check(
  pg_temp.mkday(90, 2, 1, 20, 'settled', 0)
    = '23503/group_duel_days_cycle_fkey',
  'a day belongs to the group of its cycle');

select pg_temp.check(pg_temp.mkday(1, 1, 1, 20, 'settled', 0) = 'none',
  'day 0 of cycle 1 is settled');

select pg_temp.check(
  pg_temp.mkday(91, 1, 1, 21, 'settled', 1)
    = '23514/group_duel_days_in_order',
  'a day is later than the days before it');

select pg_temp.check(
  pg_temp.mkday(92, 1, 1, 20, 'settled', 1)
    = '23505/group_duel_days_group_day_uniq',
  'a Riyadh day is decided once');

select pg_temp.check(
  pg_temp.mkmember(1, 9) = '23514/group_duel_members_roster_frozen',
  'the roster is frozen once the cycle has a day');

-- ---------------------------------------------------------------------------
-- The pairs of day 1 (players 1 to 8)
-- ---------------------------------------------------------------------------
select pg_temp.check(pg_temp.mkpair(1, 1, 1, 2, 3, 1, 'first_wins') = 'none',
  'a pair is written with its day');

select pg_temp.check(
  pg_temp.mkpair(1, 1, 1, 3, 1, 1, 'draw')
    = '23514/group_duel_pairs_once_per_day',
  'a member is first in one pair per day');

select pg_temp.check(
  pg_temp.mkpair(1, 1, 3, 2, 1, 1, 'draw')
    = '23514/group_duel_pairs_once_per_day',
  'a member is second in one pair per day');

select pg_temp.check(
  pg_temp.mkpair(1, 1, 9, 3, 1, 1, 'draw')
    = '23503/group_duel_pairs_first_fkey',
  'the first member is in the roster');

select pg_temp.check(
  pg_temp.mkpair(1, 1, 3, 9, 1, 1, 'draw')
    = '23503/group_duel_pairs_second_fkey',
  'the second member is in the roster');

select pg_temp.check(
  pg_temp.mkpair(1, 1, 3, 3, 1, 1, 'draw')
    = '23514/group_duel_pairs_distinct_chk',
  'a member does not meet himself');

select pg_temp.check(
  pg_temp.mkpair(1, 1, 3, 4, -1, 2, 'second_wins')
    = '23514/group_duel_pairs_points_chk',
  'points are not negative');

select pg_temp.check(
  pg_temp.mkpair(1, 1, 3, 4, 2, 2, 'first_wins')
    = '23514/group_duel_pairs_result_chk',
  'level points are not a win');

select pg_temp.check(
  pg_temp.mkpair(1, 1, 3, 4, 3, 1, 'second_wins')
    = '23514/group_duel_pairs_result_chk',
  'more points are not a loss');

select pg_temp.check(
  pg_temp.mkpair(1, 1, 3, 4, 1, 1, 'tie')
    = '23514/group_duel_pairs_result_chk',
  'the result is first_wins, second_wins or draw');

select pg_temp.check(
  pg_temp.mkpair(1, 1, 3, 4, 2, 2, 'draw') = 'none'
  and pg_temp.mkpair(1, 1, 5, 6, 0, 4, 'second_wins') = 'none'
  and pg_temp.mkpair(1, 1, 7, 8, 5, 1, 'first_wins') = 'none',
  'level points are a draw, and either side may win');

-- ---------------------------------------------------------------------------
-- A cancelled day takes no number
-- ---------------------------------------------------------------------------
select pg_temp.check(pg_temp.mkday(2, 1, 1, 19, 'cancelled', null) = 'none',
  'a day with no settled match is cancelled');

select pg_temp.check(
  pg_temp.mkpair(2, 1, 1, 2, 1, 1, 'draw')
    = '23514/group_duel_pairs_settled_day',
  'a cancelled day has no pairs');

select pg_temp.check(
  pg_temp.mkday(93, 1, 1, 18, 'settled', 2)
    = '23514/group_duel_days_in_sequence',
  'the cancelled day did not take number 1');

select pg_temp.check(pg_temp.mkday(3, 1, 1, 18, 'settled', 1) = 'none',
  'the next settled day is number 1');

-- Days 2 to 6 of the cycle: the cycle then holds its 7 settled days.
do $$
declare
  k integer;
begin
  for k in 2..6 loop
    perform pg_temp.check(
      pg_temp.mkday(2 + k, 1, 1, 19 - k, 'settled', k) = 'none',
      'day ' || k || ' of cycle 1 is settled');
  end loop;
end $$;

select pg_temp.check(
  pg_temp.mkday(94, 1, 1, 12, 'settled', 7)
    = '23514/group_duel_days_cycle_full',
  'an even roster of 8 plays 7 days, not 8');

select pg_temp.check(
  pg_temp.mkday(95, 1, 1, 12, 'cancelled', null)
    = '23514/group_duel_days_cycle_full',
  'a complete cycle takes no more days, cancelled ones included');

-- ---------------------------------------------------------------------------
-- The next cycle: the roster is taken again
-- ---------------------------------------------------------------------------
select pg_temp.check(
  pg_temp.mkcycle(91, 1, 2, 13) = '23514/group_duel_cycles_after_last_day',
  'a cycle begins after the last day written');

select pg_temp.check(pg_temp.mkcycle(21, 1, 2, 12) = 'none',
  'cycle 2 begins once cycle 1 is complete');

select pg_temp.check(
  pg_temp.mkday(96, 1, 1, 11, 'cancelled', null)
    = '23514/group_duel_days_current_cycle',
  'days go to the current cycle');

select pg_temp.check(
  pg_temp.mkcycle(92, 1, 3, 11) = '23514/group_duel_cycles_previous_complete',
  'a cycle with no days is not complete');

-- Players 1 to 6 stay, player 9 joins, players 7 and 8 are gone: 7 members.
do $$
declare
  i integer;
begin
  foreach i in array array[1, 2, 3, 4, 5, 6, 9] loop
    perform pg_temp.check(pg_temp.mkmember(21, i) = 'none',
      'player ' || i || ' joins the roster of cycle 2');
  end loop;
end $$;

select pg_temp.check(
  pg_temp.mkday(97, 1, 21, 13, 'settled', 0)
    = '23514/group_duel_days_after_cycle_start',
  'cycle 2 has no day before it begins');

select pg_temp.check(
  pg_temp.mkday(97, 1, 21, 11, 'settled', 0)
    = '23514/group_duel_days_rest_required',
  'one member rests each day when the roster is odd');

select pg_temp.check(pg_temp.mkday(30, 1, 21, 11, 'settled', 0, 9) = 'none',
  'day 0 of cycle 2 is settled, player 9 resting');

-- ---------------------------------------------------------------------------
-- Group 2: an odd roster of 7, resting members and meetings
-- ---------------------------------------------------------------------------
select pg_temp.check(pg_temp.mkcycle(2, 2, 1, 10) = 'none',
  'cycle 1 of group 2 is made');

do $$
declare
  i integer;
begin
  for i in 1..7 loop
    perform pg_temp.check(pg_temp.mkmember(2, i) = 'none',
      'player ' || i || ' joins the roster of cycle 1 of group 2');
  end loop;
end $$;

select pg_temp.check(
  pg_temp.mkcycle(23, 2, 2, 5) = '23514/group_duel_cycles_previous_complete',
  'cycle 2 waits for cycle 1 to be complete');

select pg_temp.check(
  pg_temp.mkday(20, 2, 2, 9, 'settled', 0, 9)
    = '23503/group_duel_days_resting_fkey',
  'the member who rests is in the roster');

-- Written as if closed an hour ago: its pairs are too late.
select pg_temp.check(
  pg_temp.mkday(20, 2, 2, 9, 'settled', 0, 7, '1 hour') = 'none',
  'day 0 of group 2 is settled, player 7 resting');

select pg_temp.check(
  pg_temp.mkpair(20, 2, 1, 2, 1, 0, 'first_wins')
    = '23514/group_duel_pairs_with_their_day',
  'the pairs are written in the transaction that writes the day');

select pg_temp.check(pg_temp.mkday(21, 2, 2, 8, 'settled', 1, 6) = 'none',
  'day 1 of group 2 is settled, player 6 resting');

select pg_temp.check(
  pg_temp.mkpair(21, 2, 1, 6, 1, 0, 'first_wins')
    = '23514/group_duel_pairs_not_resting',
  'the member who rests has no pair');

select pg_temp.check(pg_temp.mkpair(21, 2, 1, 2, 1, 0, 'first_wins') = 'none',
  'players 1 and 2 meet on day 1');

select pg_temp.check(pg_temp.mkday(22, 2, 2, 7, 'settled', 2, 5) = 'none',
  'day 2 of group 2 is settled, player 5 resting');

select pg_temp.check(
  pg_temp.mkpair(22, 2, 2, 1, 0, 0, 'draw')
    = '23505/group_duel_pairs_cycle_meeting_uniq',
  'two members meet once per cycle, whoever is listed first');

select pg_temp.check(pg_temp.mkpair(22, 2, 1, 3, 2, 2, 'draw') = 'none',
  'players 1 and 3 meet on day 2');

-- ---------------------------------------------------------------------------
-- Group 4: five members are too few to play
-- ---------------------------------------------------------------------------
select pg_temp.check(pg_temp.mkcycle(4, 4, 1, 3) = 'none',
  'cycle 1 of group 4 is made');

do $$
declare
  i integer;
begin
  for i in 1..5 loop
    perform pg_temp.check(pg_temp.mkmember(4, i) = 'none',
      'player ' || i || ' joins the roster of cycle 1 of group 4');
  end loop;
end $$;

select pg_temp.check(
  pg_temp.mkday(40, 4, 4, 2, 'cancelled', null)
    = '23514/group_duel_days_min_members',
  'a duels group needs 6 members to play a day');

-- ---------------------------------------------------------------------------
-- Nothing is changed, and rows leave only with their group
-- ---------------------------------------------------------------------------
select pg_temp.check(
  pg_temp.refusal($q$update "group".group_duel_cycles
    set starts_on = starts_on - 1 where id = pg_temp.c(1)$q$)
    = '23514/group_duel_cycles_unchanged',
  'a cycle is never changed');

select pg_temp.check(
  pg_temp.refusal($q$update "group".group_duel_members
    set created_at = now() where cycle_id = pg_temp.c(1)$q$)
    = '23514/group_duel_members_unchanged',
  'a roster is never changed');

select pg_temp.check(
  pg_temp.refusal($q$update "group".group_duel_days
    set status = 'cancelled', day_no = null where id = pg_temp.y(1)$q$)
    = '23514/group_duel_days_unchanged',
  'a day is never changed');

select pg_temp.check(
  pg_temp.refusal($q$update "group".group_duel_pairs
    set first_points = 9, result = 'first_wins'
    where day_id = pg_temp.y(1)$q$)
    = '23514/group_duel_pairs_unchanged',
  'a pair is never changed');

select pg_temp.check(
  pg_temp.refusal($q$delete from "group".group_duel_cycles
    where id = pg_temp.c(1)$q$) = '23514/group_duel_cycles_kept',
  'a group keeps its cycles');

select pg_temp.check(
  pg_temp.refusal($q$delete from "group".group_duel_members
    where cycle_id = pg_temp.c(1)$q$) = '23514/group_duel_members_kept',
  'a cycle keeps its roster');

select pg_temp.check(
  pg_temp.refusal($q$delete from "group".group_duel_days
    where id = pg_temp.y(1)$q$) = '23514/group_duel_days_kept',
  'a cycle keeps its days');

select pg_temp.check(
  pg_temp.refusal($q$delete from "group".group_duel_pairs
    where day_id = pg_temp.y(1)$q$) = '23514/group_duel_pairs_kept',
  'a cycle keeps its pairs');

-- ---------------------------------------------------------------------------
-- Server-only, and the migration recorded itself
-- ---------------------------------------------------------------------------
select pg_temp.check(
  (select bool_and(relrowsecurity) from pg_class
    where oid in ('"group".group_duel_cycles'::regclass,
                  '"group".group_duel_members'::regclass,
                  '"group".group_duel_days'::regclass,
                  '"group".group_duel_pairs'::regclass))
  and not exists (
    select 1
      from unnest(array['"group".group_duel_cycles',
                        '"group".group_duel_members',
                        '"group".group_duel_days',
                        '"group".group_duel_pairs']) as tb,
           unnest(array['anon', 'authenticated']) as r,
           unnest(array['select', 'insert', 'update', 'delete']) as p
     where has_table_privilege(r::name, tb, p)),
  'the four tables are server-only: RLS on, nothing granted to anon or '
  'authenticated');

select pg_temp.check(
  not exists (
    select 1
      from unnest(array[
             '"group".check_group_duel_cycle_insert()',
             '"group".check_group_duel_member_insert()',
             '"group".check_group_duel_day_insert()',
             '"group".check_group_duel_pair_insert()',
             '"group".reject_group_duel_update()',
             '"group".check_group_duel_cycle_delete()',
             '"group".check_group_duel_member_delete()',
             '"group".check_group_duel_day_delete()',
             '"group".check_group_duel_pair_delete()']) as f,
           unnest(array['anon', 'authenticated']) as r
     where has_function_privilege(r::name, f, 'execute')),
  'the guard functions are not open to anon or authenticated');

select pg_temp.check(
  (select count(*) = 1 from ops.applied_migrations
    where version = '0245_group_duels'),
  'the migration recorded itself');

-- ---------------------------------------------------------------------------
-- Deleting a group takes its cycles, rosters, days and pairs with it
-- ---------------------------------------------------------------------------
delete from "group".groups
 where id in (pg_temp.g(1), pg_temp.g(2), pg_temp.g(4));

select pg_temp.check(
  not exists (select 1 from "group".group_duel_cycles
               where group_id in (pg_temp.g(1), pg_temp.g(2), pg_temp.g(4)))
  and not exists (select 1 from "group".group_duel_members
                   where cycle_id in (pg_temp.c(1), pg_temp.c(2),
                                      pg_temp.c(4), pg_temp.c(21)))
  and not exists (select 1 from "group".group_duel_days
                   where cycle_id in (pg_temp.c(1), pg_temp.c(2),
                                      pg_temp.c(4), pg_temp.c(21)))
  and not exists (select 1 from "group".group_duel_pairs
                   where cycle_id in (pg_temp.c(1), pg_temp.c(2),
                                      pg_temp.c(4), pg_temp.c(21))),
  'deleting a group takes its cycles, rosters, days and pairs with it');

rollback;
