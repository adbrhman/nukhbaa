-- End-to-end test for migration 0244: the two-leg ties of the team rooms.
-- An odd number of teams and an odd team size are kept; a tie belongs to a
-- team room that no longer gathers, with teams of that room; a team meets
-- once per stage and only winners go on; a bye is born decided and has no
-- legs; a leg has a host that is one of the two teams (none for the extra
-- time), a team hosts once, the legs follow the rounds, the draw is kept and
-- a result is written once; a tie is decided once, after its two legs, on
-- aggregate, extra time or tie-break, in agreement with the totals; ties and
-- legs leave only with their room; both tables are server-only; the migration
-- recorded itself. Rolled back at the end, so it can run any number of times
-- on the same database.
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

-- Players, rooms, groups, teams and ties of this test, by number.
create function pg_temp.u(n integer) returns uuid
language sql immutable as $$
  select ('00000000-0244-4000-8242-' || lpad(n::text, 12, '0'))::uuid
$$;
create function pg_temp.d(n integer) returns uuid
language sql immutable as $$
  select ('00000000-0244-4000-8243-' || lpad(n::text, 12, '0'))::uuid
$$;
create function pg_temp.g(n integer) returns uuid
language sql immutable as $$
  select ('00000000-0244-4000-8244-' || lpad(n::text, 12, '0'))::uuid
$$;
create function pg_temp.t(n integer) returns uuid
language sql immutable as $$
  select ('00000000-0244-4000-8245-' || lpad(n::text, 12, '0'))::uuid
$$;
create function pg_temp.x(n integer) returns uuid
language sql immutable as $$
  select ('00000000-0244-4000-8246-' || lpad(n::text, 12, '0'))::uuid
$$;

-- Settles a leg with the points of the first and the second team.
create function pg_temp.settle(tie integer, leg integer, a integer, b integer)
returns text language sql as $$
  select pg_temp.refusal(format(
    'update gamification.friend_duel_tie_legs
        set first_points = %s, second_points = %s, settled_at = now()
      where tie_id = pg_temp.x(%s) and leg_no = %s', a, b, tie, leg))
$$;

-- Decides a tie for team [winner] as [kind].
create function pg_temp.decide(tie integer, winner integer, kind text)
returns text language sql as $$
  select pg_temp.refusal(format(
    'update gamification.friend_duel_ties
        set winner_team_id = pg_temp.t(%s), decided_by = %L, decided_at = now()
      where id = pg_temp.x(%s)', winner, kind, tie))
$$;

-- Players 1 to 33 are in the group, player 34 is the owner of the app.
insert into auth.users (id, email, email_confirmed_at)
select pg_temp.u(i), 'tl' || i || '@t.io', now()
  from generate_series(1, 34) as i;
insert into identity.users (id, email, display_name)
select pg_temp.u(i), 'tl' || i || '@t.io', 'Player ' || i
  from generate_series(1, 33) as i;
insert into identity.users (id, email, display_name, role)
values (pg_temp.u(34), 'tl34@t.io', 'App Owner', 'admin');

insert into "group".groups (id, owner_id, name, invite_code)
values (pg_temp.g(1), pg_temp.u(1), 'Group A', 'TL244AAAAA');
insert into "group".group_memberships (id, group_id, user_id, role)
select gen_random_uuid(), pg_temp.g(1), pg_temp.u(i),
       (case when i = 1 then 'owner' else 'member' end)::"group".group_role
  from generate_series(1, 33) as i;

-- ---------------------------------------------------------------------------
-- Parity lifted: 3 teams of 7, 2 teams of 6
-- ---------------------------------------------------------------------------
insert into gamification.friend_duels (id, group_id, creator_id, name, size)
values (pg_temp.d(1), pg_temp.g(1), pg_temp.u(1), 'Solo Room', 10);

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size, mode, team_size)
    values (pg_temp.d(10), pg_temp.g(1), pg_temp.u(2), 'Odd Cup', 21,
            'teams', 7)$q$) = 'none',
  'a team room of 3 teams of 7 is kept');

insert into gamification.friend_duels
  (id, group_id, creator_id, name, size, mode, team_size)
values (pg_temp.d(13), pg_temp.g(1), pg_temp.u(22), 'Final Only', 12,
        'teams', 6),
       (pg_temp.d(14), pg_temp.g(1), pg_temp.u(3), 'Gathering', 12,
        'teams', 6);

insert into gamification.friend_duel_teams (id, duel_id, leader_id, name)
values (pg_temp.t(1), pg_temp.d(10), pg_temp.u(2), 'One'),
       (pg_temp.t(2), pg_temp.d(10), pg_temp.u(8), 'Two'),
       (pg_temp.t(3), pg_temp.d(10), pg_temp.u(15), 'Three'),
       (pg_temp.t(31), pg_temp.d(13), pg_temp.u(22), 'Red'),
       (pg_temp.t(32), pg_temp.d(13), pg_temp.u(28), 'Blue');
insert into gamification.friend_duel_members (duel_id, user_id, team_id)
select pg_temp.d(10), pg_temp.u(i), pg_temp.t((i - 1) / 7 + 1)
  from generate_series(1, 21) as i;
insert into gamification.friend_duel_members (duel_id, user_id, team_id)
select pg_temp.d(13), pg_temp.u(i),
       pg_temp.t(case when i < 28 then 31 else 32 end)
  from generate_series(22, 33) as i;

update gamification.friend_duels set status = 'awaiting_approval'
 where id in (pg_temp.d(10), pg_temp.d(13));
update gamification.friend_duel_teams set slot = 0
 where id in (pg_temp.t(1), pg_temp.t(31));
update gamification.friend_duel_teams set slot = 1
 where id in (pg_temp.t(2), pg_temp.t(32));
update gamification.friend_duel_teams set slot = 2 where id = pg_temp.t(3);

-- ---------------------------------------------------------------------------
-- Making ties (room d(10): tie x(1) of teams 1 and 2, bye x(2) of team 3)
-- ---------------------------------------------------------------------------
select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_ties
    (id, duel_id, stage, place, first_team_id, second_team_id)
    values (pg_temp.x(90), pg_temp.d(1), 1, 0, pg_temp.t(1),
            pg_temp.t(2))$q$)
    = '23514/friend_duel_ties_in_team_room',
  'an individual room takes no tie');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_ties
    (id, duel_id, stage, place, first_team_id, second_team_id)
    values (pg_temp.x(90), pg_temp.d(14), 1, 0, pg_temp.t(1),
            pg_temp.t(2))$q$)
    = '23514/friend_duel_ties_while_playing',
  'a gathering room takes no tie');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_ties
    (id, duel_id, stage, place, first_team_id, second_team_id)
    values (pg_temp.x(90), pg_temp.d(10), 1, 0, pg_temp.t(31),
            pg_temp.t(2))$q$)
    = '23503/friend_duel_ties_first_team_fkey',
  'the first team is a team of the room');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_ties
    (id, duel_id, stage, place, first_team_id, second_team_id)
    values (pg_temp.x(90), pg_temp.d(10), 1, 0, pg_temp.t(1),
            pg_temp.t(31))$q$)
    = '23503/friend_duel_ties_second_team_fkey',
  'the second team is a team of the room');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_ties
    (id, duel_id, stage, place, first_team_id, second_team_id)
    values (pg_temp.x(90), pg_temp.d(10), 1, 0, pg_temp.t(1),
            pg_temp.t(1))$q$)
    = '23514/friend_duel_ties_distinct_chk',
  'a team does not meet itself');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_ties
    (id, duel_id, stage, place, first_team_id, second_team_id,
     winner_team_id, decided_by, decided_at)
    values (pg_temp.x(90), pg_temp.d(10), 1, 0, pg_temp.t(1), pg_temp.t(2),
            pg_temp.t(1), 'aggregate', now())$q$)
    = '23514/friend_duel_ties_born_undecided',
  'a tie of two teams is born undecided');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_ties
    (id, duel_id, stage, place, first_team_id)
    values (pg_temp.x(90), pg_temp.d(10), 1, 1, pg_temp.t(3))$q$)
    = '23514/friend_duel_ties_bye_chk',
  'a bye is born decided');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_ties
    (id, duel_id, stage, place, first_team_id, second_team_id)
    values (pg_temp.x(90), pg_temp.d(10), 1, 4, pg_temp.t(1),
            pg_temp.t(2))$q$)
    = '23514/friend_duel_ties_place_chk',
  'a place outside 0..3 is refused');

insert into gamification.friend_duel_ties
  (id, duel_id, stage, place, first_team_id, second_team_id)
values (pg_temp.x(1), pg_temp.d(10), 1, 0, pg_temp.t(1), pg_temp.t(2));

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_ties
    (id, duel_id, stage, place, first_team_id, winner_team_id, decided_by,
     decided_at)
    values (pg_temp.x(90), pg_temp.d(10), 1, 0, pg_temp.t(3), pg_temp.t(3),
            'bye', now())$q$)
    = '23505/friend_duel_ties_place_uniq',
  'a place of a stage holds one tie');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_ties
    (id, duel_id, stage, place, first_team_id, second_team_id)
    values (pg_temp.x(90), pg_temp.d(10), 1, 1, pg_temp.t(3),
            pg_temp.t(2))$q$)
    = '23514/friend_duel_ties_team_once_per_stage',
  'a team meets once per stage');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_ties
    (id, duel_id, stage, place, first_team_id, winner_team_id, decided_by,
     decided_at)
    values (pg_temp.x(2), pg_temp.d(10), 1, 1, pg_temp.t(3), pg_temp.t(3),
            'bye', now())$q$) = 'none',
  'the odd team out takes a bye');

-- ---------------------------------------------------------------------------
-- Legs: the host, the order, the draw
-- ---------------------------------------------------------------------------
select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_tie_legs
    (tie_id, leg_no, round_no, host_team_id)
    values (pg_temp.x(2), 1, 1, pg_temp.t(3))$q$)
    = '23514/friend_duel_tie_legs_no_leg_for_bye',
  'a bye has no legs');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_tie_legs
    (tie_id, leg_no, round_no, host_team_id)
    values (pg_temp.x(1), 1, 1, pg_temp.t(3))$q$)
    = '23514/friend_duel_tie_legs_host_in_tie',
  'the host is one of the two teams');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_tie_legs
    (tie_id, leg_no, round_no) values (pg_temp.x(1), 1, 1)$q$)
    = '23514/friend_duel_tie_legs_host_chk',
  'a leg has a host');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_tie_legs
    (tie_id, leg_no, round_no, host_team_id)
    values (pg_temp.x(1), 4, 1, pg_temp.t(1))$q$)
    = '23514/friend_duel_tie_legs_leg_no_chk',
  'there is no fourth leg');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_tie_legs
    (tie_id, leg_no, round_no, host_team_id)
    values (pg_temp.x(1), 1, 0, pg_temp.t(1))$q$)
    = '23514/friend_duel_tie_legs_round_no_chk',
  'a round number starts at 1');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_tie_legs
    (tie_id, leg_no, round_no, host_team_id, first_points, second_points,
     settled_at)
    values (pg_temp.x(1), 1, 1, pg_temp.t(1), 1, 0, now())$q$)
    = '23514/friend_duel_tie_legs_settled_later',
  'a leg is born unsettled');

insert into gamification.friend_duel_tie_legs
  (tie_id, leg_no, round_no, host_team_id)
values (pg_temp.x(1), 1, 1, pg_temp.t(1));

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_tie_legs
    (tie_id, leg_no, round_no, host_team_id)
    values (pg_temp.x(1), 2, 2, pg_temp.t(1))$q$)
    = '23505/friend_duel_tie_legs_tie_host_uniq',
  'a team hosts one leg of a tie');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_tie_legs
    (tie_id, leg_no, round_no, host_team_id)
    values (pg_temp.x(1), 2, 1, pg_temp.t(2))$q$)
    = '23514/friend_duel_tie_legs_round_order',
  'the second leg is played after the first');

insert into gamification.friend_duel_tie_legs
  (tie_id, leg_no, round_no, host_team_id)
values (pg_temp.x(1), 2, 2, pg_temp.t(2));

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duel_tie_legs
    set host_team_id = pg_temp.t(3)
    where tie_id = pg_temp.x(1) and leg_no = 1$q$)
    = '23514/friend_duel_tie_legs_identity_kept',
  'the draw of the host is kept');

select pg_temp.check(
  pg_temp.settle(1, 1, 3, 2)
    = '23514/friend_duel_tie_legs_settle_while_playing',
  'no leg is settled before the room runs');

update gamification.friend_duels set turns = array[1, 2]::smallint[]
 where id = pg_temp.d(10);
update gamification.friend_duels set turns = array[1]::smallint[]
 where id = pg_temp.d(13);
update gamification.friend_duels
   set status = 'running', approved_by = pg_temp.u(34), approved_at = now()
 where id in (pg_temp.d(10), pg_temp.d(13));

-- ---------------------------------------------------------------------------
-- Results, extra time and the decision (tie x(1): 3-2, 1-2, then 2-1)
-- ---------------------------------------------------------------------------
select pg_temp.check(
  pg_temp.decide(1, 1, 'aggregate')
    = '23514/friend_duel_ties_legs_to_decide',
  'a tie is not decided before its two legs');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duel_tie_legs
    set first_points = 3 where tie_id = pg_temp.x(1) and leg_no = 1$q$)
    = '23514/friend_duel_tie_legs_points_chk',
  'a result is both points and its time');

select pg_temp.check(
  pg_temp.settle(1, 1, -1, 0) = '23514/friend_duel_tie_legs_points_chk',
  'points are never negative');

select pg_temp.check(pg_temp.settle(1, 1, 3, 2) = 'none', 'leg 1 is settled');

select pg_temp.check(
  pg_temp.settle(1, 1, 4, 2) = '23514/friend_duel_tie_legs_result_kept',
  'a result is written once');

select pg_temp.check(pg_temp.settle(1, 2, 1, 2) = 'none', 'leg 2 is settled');

select pg_temp.check(
  pg_temp.decide(1, 1, 'aggregate')
    = '23514/friend_duel_ties_aggregate_winner',
  'a level tie has no aggregate winner');

select pg_temp.check(
  pg_temp.decide(1, 1, 'extra_time')
    = '23514/friend_duel_ties_extra_time_winner',
  'no extra time winner without the extra time');

select pg_temp.check(
  pg_temp.decide(1, 1, 'tiebreak')
    = '23514/friend_duel_ties_tiebreak_level',
  'no tie-break before the extra time');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_tie_legs
    (tie_id, leg_no, round_no, host_team_id)
    values (pg_temp.x(1), 3, 3, pg_temp.t(1))$q$)
    = '23514/friend_duel_tie_legs_host_chk',
  'the extra time has no host');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_tie_legs
    (tie_id, leg_no, round_no) values (pg_temp.x(1), 3, 2)$q$)
    = '23514/friend_duel_tie_legs_round_order',
  'the extra time is played after the two legs');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_tie_legs
    (tie_id, leg_no, round_no) values (pg_temp.x(1), 3, 3)$q$) = 'none',
  'a level tie takes an extra time');

select pg_temp.check(pg_temp.settle(1, 3, 2, 1) = 'none',
  'the extra time is settled');

select pg_temp.check(
  pg_temp.decide(1, 2, 'extra_time')
    = '23514/friend_duel_ties_extra_time_winner',
  'the team behind does not win the extra time');

select pg_temp.check(
  pg_temp.decide(1, 1, 'tiebreak')
    = '23514/friend_duel_ties_tiebreak_level',
  'no tie-break when the extra time separates the teams');

select pg_temp.check(
  pg_temp.decide(1, 1, 'bye') = '23514/friend_duel_ties_decision_kind',
  'a tie of two teams is not decided as a bye');

select pg_temp.check(pg_temp.decide(1, 1, 'extra_time') = 'none',
  'the team ahead after the extra time wins the tie');

select pg_temp.check(
  pg_temp.decide(1, 2, 'extra_time')
    = '23514/friend_duel_ties_decision_kept',
  'a decision is written once');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_tie_legs
    (tie_id, leg_no, round_no) values (pg_temp.x(1), 3, 4)$q$)
    = '23514/friend_duel_tie_legs_tie_decided',
  'a decided tie takes no more legs');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duel_ties
    set stage = 2 where id = pg_temp.x(1)$q$)
    = '23514/friend_duel_ties_identity_kept',
  'a tie keeps its stage');

-- ---------------------------------------------------------------------------
-- The second stage: winners only, then a tie-break (x(3): teams 1 and 3)
-- ---------------------------------------------------------------------------
select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_ties
    (id, duel_id, stage, place, first_team_id, second_team_id)
    values (pg_temp.x(90), pg_temp.d(10), 2, 0, pg_temp.t(2),
            pg_temp.t(3))$q$)
    = '23514/friend_duel_ties_winners_advance',
  'a loser does not play again (first side)');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_ties
    (id, duel_id, stage, place, first_team_id, second_team_id)
    values (pg_temp.x(90), pg_temp.d(10), 2, 0, pg_temp.t(3),
            pg_temp.t(2))$q$)
    = '23514/friend_duel_ties_winners_advance',
  'a loser does not play again (second side)');

insert into gamification.friend_duel_ties
  (id, duel_id, stage, place, first_team_id, second_team_id)
values (pg_temp.x(3), pg_temp.d(10), 2, 0, pg_temp.t(1), pg_temp.t(3));
insert into gamification.friend_duel_tie_legs
  (tie_id, leg_no, round_no, host_team_id)
values (pg_temp.x(3), 1, 4, pg_temp.t(3)),
       (pg_temp.x(3), 2, 5, pg_temp.t(1));

select pg_temp.check(
  pg_temp.settle(3, 1, 2, 2) = 'none' and pg_temp.settle(3, 2, 1, 1) = 'none',
  'the two legs of the final are settled');

insert into gamification.friend_duel_tie_legs (tie_id, leg_no, round_no)
values (pg_temp.x(3), 3, 6);

select pg_temp.check(pg_temp.settle(3, 3, 0, 0) = 'none',
  'a level extra time is settled');

select pg_temp.check(
  pg_temp.decide(3, 3, 'extra_time')
    = '23514/friend_duel_ties_extra_time_winner',
  'a level extra time has no winner of its own');

select pg_temp.check(pg_temp.decide(3, 3, 'tiebreak') = 'none',
  'a tie-break gives the level final to either team');

-- ---------------------------------------------------------------------------
-- On aggregate (room d(13), tie x(4): 4-1, 0-2)
-- ---------------------------------------------------------------------------
insert into gamification.friend_duel_ties
  (id, duel_id, stage, place, first_team_id, second_team_id)
values (pg_temp.x(4), pg_temp.d(13), 1, 0, pg_temp.t(31), pg_temp.t(32));
insert into gamification.friend_duel_tie_legs
  (tie_id, leg_no, round_no, host_team_id)
values (pg_temp.x(4), 1, 1, pg_temp.t(32)),
       (pg_temp.x(4), 2, 2, pg_temp.t(31));

select pg_temp.check(
  pg_temp.settle(4, 1, 4, 1) = 'none' and pg_temp.settle(4, 2, 0, 2) = 'none',
  'both legs are settled, 4-3 over the two');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_tie_legs
    (tie_id, leg_no, round_no) values (pg_temp.x(4), 3, 3)$q$)
    = '23514/friend_duel_tie_legs_extra_time_when_level',
  'no extra time when the legs are not level');

select pg_temp.check(
  pg_temp.decide(4, 32, 'aggregate')
    = '23514/friend_duel_ties_aggregate_winner',
  'the team behind on aggregate does not win');

select pg_temp.check(pg_temp.decide(4, 31, 'aggregate') = 'none',
  'the team ahead on aggregate wins');

-- ---------------------------------------------------------------------------
-- Ties and legs leave only with their room
-- ---------------------------------------------------------------------------
select pg_temp.check(
  pg_temp.refusal($q$delete from gamification.friend_duel_ties
    where id = pg_temp.x(1)$q$) = '23514/friend_duel_ties_kept',
  'a room keeps its ties');

select pg_temp.check(
  pg_temp.refusal($q$delete from gamification.friend_duel_tie_legs
    where tie_id = pg_temp.x(1) and leg_no = 1$q$)
    = '23514/friend_duel_tie_legs_kept',
  'a tie keeps its legs');

-- ---------------------------------------------------------------------------
-- Server-only, and the migration recorded itself
-- ---------------------------------------------------------------------------
select pg_temp.check(
  (select bool_and(relrowsecurity) from pg_class
    where oid in ('gamification.friend_duel_ties'::regclass,
                  'gamification.friend_duel_tie_legs'::regclass))
  and not exists (
    select 1
      from unnest(array['gamification.friend_duel_ties',
                        'gamification.friend_duel_tie_legs']) as tb,
           unnest(array['anon', 'authenticated']) as r,
           unnest(array['select', 'insert', 'update', 'delete']) as p
     where has_table_privilege(r::name, tb, p)),
  'both tables are server-only: RLS on, nothing granted to anon or '
  'authenticated');

select pg_temp.check(
  not exists (
    select 1
      from unnest(array[
             'gamification.check_friend_duel_tie_insert()',
             'gamification.check_friend_duel_tie_update()',
             'gamification.check_friend_duel_tie_delete()',
             'gamification.check_friend_duel_tie_leg_insert()',
             'gamification.check_friend_duel_tie_leg_update()',
             'gamification.check_friend_duel_tie_leg_delete()']) as f,
           unnest(array['anon', 'authenticated']) as r
     where has_function_privilege(r::name, f, 'execute')),
  'the guard functions are not open to anon or authenticated');

select pg_temp.check(
  (select count(*) = 1 from ops.applied_migrations
    where version = '0244_friend_duel_ties'),
  'the migration recorded itself');

-- ---------------------------------------------------------------------------
-- Deleting the group takes its rooms, ties and legs with it
-- ---------------------------------------------------------------------------
delete from "group".groups where id = pg_temp.g(1);

select pg_temp.check(
  not exists (select 1 from gamification.friend_duel_ties
               where duel_id in (pg_temp.d(10), pg_temp.d(13)))
  and not exists (select 1 from gamification.friend_duel_tie_legs
                   where tie_id in (pg_temp.x(1), pg_temp.x(3),
                                    pg_temp.x(4))),
  'deleting a group takes the ties and legs of its rooms with it');

rollback;
