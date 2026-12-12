-- End-to-end test for migration 0242: the team mode of the friend duel rooms.
-- An individual room is born as before; a team room has a whole shape (teams
-- even 2..8, team size even 6..30, size = teams x team size); a team is
-- opened only in a gathering team room, by a member of the group, once per
-- leader, with its own name, never above the number of teams; a player joins
-- a team of his own room, once, below the team size, and never changes team;
-- to leave gathering every team is full, led by one of its players, and the
-- organizer leads one; seats belong to the teams, are set once at review, and
-- the round order is as long as the teams; a team leaves only while the room
-- gathers; the champion of a team room is one of its teams, written once;
-- deleting a group takes a team room with it; the table is server-only; the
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

-- Players, rooms, groups and teams of this test, by number.
create function pg_temp.u(n integer) returns uuid
language sql immutable as $$
  select ('00000000-0242-4000-8242-' || lpad(n::text, 12, '0'))::uuid
$$;
create function pg_temp.d(n integer) returns uuid
language sql immutable as $$
  select ('00000000-0242-4000-8243-' || lpad(n::text, 12, '0'))::uuid
$$;
create function pg_temp.g(n integer) returns uuid
language sql immutable as $$
  select ('00000000-0242-4000-8244-' || lpad(n::text, 12, '0'))::uuid
$$;
create function pg_temp.t(n integer) returns uuid
language sql immutable as $$
  select ('00000000-0242-4000-8245-' || lpad(n::text, 12, '0'))::uuid
$$;

-- Players 1 to 30 are in group A. Players 19 to 30 are also in group B (its
-- owner is player 30). Player 31 is in no group, player 32 is the owner of
-- the app (the approver).
insert into auth.users (id, email, email_confirmed_at)
select pg_temp.u(i), 'tm' || i || '@t.io', now()
  from generate_series(1, 32) as i;
insert into identity.users (id, email, display_name)
select pg_temp.u(i), 'tm' || i || '@t.io', 'Player ' || i
  from generate_series(1, 31) as i;
insert into identity.users (id, email, display_name, role)
values (pg_temp.u(32), 'tm32@t.io', 'App Owner', 'admin');

insert into "group".groups (id, owner_id, name, invite_code) values
  (pg_temp.g(1), pg_temp.u(1), 'Group A', 'TM242AAAAA'),
  (pg_temp.g(2), pg_temp.u(30), 'Group B', 'TM242BBBBB');
insert into "group".group_memberships (id, group_id, user_id, role)
select gen_random_uuid(), pg_temp.g(1), pg_temp.u(i),
       (case when i = 1 then 'owner' else 'member' end)::"group".group_role
  from generate_series(1, 30) as i;
insert into "group".group_memberships (id, group_id, user_id, role)
select gen_random_uuid(), pg_temp.g(2), pg_temp.u(i),
       (case when i = 30 then 'owner' else 'member' end)::"group".group_role
  from generate_series(19, 30) as i;

-- ---------------------------------------------------------------------------
-- The mode and the shape of a room
-- ---------------------------------------------------------------------------
insert into gamification.friend_duels (id, group_id, creator_id, name, size)
values (pg_temp.d(1), pg_temp.g(1), pg_temp.u(1), 'Solo Room', 10);

select pg_temp.check(
  (select mode = 'individual' and team_size is null
          and champion_team_id is null and size = 10
     from gamification.friend_duels where id = pg_temp.d(1)),
  'a room opened as before is an individual room, with no team size');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size)
    values (pg_temp.d(90), pg_temp.g(1), pg_temp.u(5), 'Small', 8)$q$)
    = '23514/friend_duels_size_chk',
  'an individual room of 8 is still refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size, mode, team_size)
    values (pg_temp.d(90), pg_temp.g(1), pg_temp.u(5), 'Duo', 10, 'duo',
            null)$q$)
    = '23514/friend_duels_mode_chk',
  'an unknown mode is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size, mode, team_size)
    values (pg_temp.d(90), pg_temp.g(1), pg_temp.u(5), 'Odd Solo', 12,
            'individual', 6)$q$)
    = '23514/friend_duels_team_size_chk',
  'an individual room has no team size');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size, mode, team_size)
    values (pg_temp.d(90), pg_temp.g(1), pg_temp.u(5), 'No Size', 24,
            'teams', null)$q$)
    = '23514/friend_duels_team_size_chk',
  'a team room without a team size is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size, mode, team_size)
    values (pg_temp.d(90), pg_temp.g(1), pg_temp.u(5), 'Odd Team', 24,
            'teams', 7)$q$)
    = '23514/friend_duels_team_size_chk',
  'a team size that is odd is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size, mode, team_size)
    values (pg_temp.d(90), pg_temp.g(1), pg_temp.u(5), 'Tiny Team', 20,
            'teams', 4)$q$)
    = '23514/friend_duels_team_size_chk',
  'a team size below 6 is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size, mode, team_size)
    values (pg_temp.d(90), pg_temp.g(1), pg_temp.u(5), 'Huge Team', 64,
            'teams', 32)$q$)
    = '23514/friend_duels_team_size_chk',
  'a team size above 30 is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size, mode, team_size)
    values (pg_temp.d(90), pg_temp.g(1), pg_temp.u(5), 'Ragged', 20,
            'teams', 6)$q$)
    = '23514/friend_duels_team_size_chk',
  'a size that is not teams x team size is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size, mode, team_size)
    values (pg_temp.d(90), pg_temp.g(1), pg_temp.u(5), 'Three Teams', 18,
            'teams', 6)$q$)
    = '23514/friend_duels_team_size_chk',
  'an odd number of teams is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size, mode, team_size)
    values (pg_temp.d(90), pg_temp.g(1), pg_temp.u(5), 'Ten Teams', 60,
            'teams', 6)$q$)
    = '23514/friend_duels_team_size_chk',
  'more than 8 teams is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size, mode, team_size)
    values (pg_temp.d(90), pg_temp.g(1), pg_temp.u(5), 'One Team', 6,
            'teams', 6)$q$)
    = '23514/friend_duels_team_size_chk',
  'a single team is refused');

-- Four teams of 6, eight teams of 30, two teams of 6: all kept.
select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size, mode, team_size)
    values (pg_temp.d(10), pg_temp.g(1), pg_temp.u(2), 'Cup', 24,
            'teams', 6)$q$) = 'none',
  'a team room of 4 teams of 6 is kept');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size, mode, team_size)
    values (pg_temp.d(11), pg_temp.g(1), pg_temp.u(3), 'Big Cup', 240,
            'teams', 30)$q$) = 'none',
  'a team room of 8 teams of 30 is kept');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size, mode, team_size)
    values (pg_temp.d(12), pg_temp.g(1), pg_temp.u(4), 'Final Only', 12,
            'teams', 6)$q$) = 'none',
  'a team room of 2 teams of 6 is kept');

select pg_temp.check(
  (select mode = 'teams' and team_size = 6 and size = 24
          and status = 'gathering' and champion_team_id is null
          and turns is null
     from gamification.friend_duels where id = pg_temp.d(10)),
  'a team room is born gathering, with its mode, team size and players');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set mode = 'individual' where id = pg_temp.d(10)$q$)
    = '23514/friend_duels_identity_kept',
  'the mode of a room never changes');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set team_size = 8 where id = pg_temp.d(10)$q$)
    = '23514/friend_duels_identity_kept',
  'the team size of a room never changes');

-- ---------------------------------------------------------------------------
-- Opening teams (the room of 2 teams: d(12); the room of 4 teams: d(10))
-- ---------------------------------------------------------------------------
select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_teams
    (id, duel_id, leader_id, name)
    values (pg_temp.t(90), pg_temp.d(1), pg_temp.u(5), 'Solo Team')$q$)
    = '23514/friend_duel_teams_in_team_room',
  'an individual room takes no team');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_teams
    (id, duel_id, leader_id, name)
    values (pg_temp.t(90), pg_temp.d(99), pg_temp.u(5), 'Lost Team')$q$)
    = '23503/friend_duel_teams_duel_id_fkey',
  'a team of a room that does not exist is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_teams
    (id, duel_id, leader_id, name)
    values (pg_temp.t(90), pg_temp.d(10), pg_temp.u(31), 'Ghost')$q$)
    = '23514/friend_duel_teams_leader_in_group',
  'a player of no group cannot lead a team of the group');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_teams
    (id, duel_id, leader_id, name, slot)
    values (pg_temp.t(90), pg_temp.d(10), pg_temp.u(8), 'Early', 0)$q$)
    = '23514/friend_duel_teams_drawn_later',
  'a team cannot take a seat when it is opened');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_teams
    (id, duel_id, leader_id, name)
    values (pg_temp.t(90), pg_temp.d(10), pg_temp.u(8), '   ')$q$)
    = '23514/friend_duel_teams_name_len_chk',
  'a team whose name is blanks is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_teams
    (id, duel_id, leader_id, name)
    values (pg_temp.t(90), pg_temp.d(10), pg_temp.u(8), repeat('x', 41))$q$)
    = '23514/friend_duel_teams_name_len_chk',
  'a team name of 41 characters is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_teams
    (id, duel_id, leader_id, name)
    values (pg_temp.t(90), pg_temp.d(10), pg_temp.u(8), null)$q$)
    like '23502/%',
  'a team without a name is refused');

-- The organizer of the room leads the first team.
insert into gamification.friend_duel_teams (id, duel_id, leader_id, name)
values (pg_temp.t(1), pg_temp.d(10), pg_temp.u(2), 'Shoala');

select pg_temp.check(
  (select slot is null and created_at is not null
          and duel_id = pg_temp.d(10) and leader_id = pg_temp.u(2)
     from gamification.friend_duel_teams where id = pg_temp.t(1)),
  'a team is born with its room and leader, and no seat yet');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_teams
    (id, duel_id, leader_id, name)
    values (pg_temp.t(90), pg_temp.d(10), pg_temp.u(2), 'Other')$q$)
    = '23505/friend_duel_teams_leader_uniq',
  'a leader opens one team per room');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_teams
    (id, duel_id, leader_id, name)
    values (pg_temp.t(90), pg_temp.d(10), pg_temp.u(8), 'SHOALA ')$q$)
    = '23505/friend_duel_teams_name_uniq',
  'two teams of a room never share a name, case and edge blanks ignored');

insert into gamification.friend_duel_teams (id, duel_id, leader_id, name)
values (pg_temp.t(2), pg_temp.d(10), pg_temp.u(8), 'Ahli'),
       (pg_temp.t(3), pg_temp.d(10), pg_temp.u(14), 'Yarmouk'),
       (pg_temp.t(4), pg_temp.d(10), pg_temp.u(20), 'Wehda');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_teams
    (id, duel_id, leader_id, name)
    values (pg_temp.t(90), pg_temp.d(10), pg_temp.u(26), 'Extra')$q$)
    = '23514/friend_duel_teams_room_full',
  'a room of 4 teams takes no fifth team');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_teams
    (id, duel_id, leader_id, name)
    values (pg_temp.t(2), pg_temp.d(12), pg_temp.u(9), 'Same Id')$q$)
    = '23505/friend_duel_teams_pkey',
  'a team id belongs to one team');

-- ---------------------------------------------------------------------------
-- Joining a team (room d(10))
-- ---------------------------------------------------------------------------
select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_members
    (duel_id, user_id) values (pg_temp.d(10), pg_temp.u(3))$q$)
    = '23514/friend_duel_members_team_required',
  'a player of a team room joins a team');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_members
    (duel_id, user_id, team_id)
    values (pg_temp.d(1), pg_temp.u(3), pg_temp.t(1))$q$)
    = '23514/friend_duel_members_no_team_in_individual',
  'a player of an individual room has no team');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_members
    (duel_id, user_id, team_id)
    values (pg_temp.d(12), pg_temp.u(9), pg_temp.t(1))$q$)
    = '23503/friend_duel_members_team_fkey',
  'a player cannot join a team of another room');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_members
    (duel_id, user_id, team_id)
    values (pg_temp.d(10), pg_temp.u(31), pg_temp.t(1))$q$)
    = '23514/friend_duel_members_in_group',
  'a player of no group cannot join a team of the group');

-- The first team, leader included: 6 players.
insert into gamification.friend_duel_members (duel_id, user_id, team_id)
select pg_temp.d(10), pg_temp.u(i), pg_temp.t(1)
  from generate_series(2, 7) as i;

select pg_temp.check(
  (select count(*) = 6 and count(slot) = 0
     from gamification.friend_duel_members
    where duel_id = pg_temp.d(10) and team_id = pg_temp.t(1)),
  'players join their team with no seat yet');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_members
    (duel_id, user_id, team_id)
    values (pg_temp.d(10), pg_temp.u(27), pg_temp.t(1))$q$)
    = '23514/friend_duel_members_team_full',
  'no player joins a team above the team size');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_members
    (duel_id, user_id, team_id)
    values (pg_temp.d(10), pg_temp.u(2), pg_temp.t(2))$q$)
    = '23505/friend_duel_members_pkey',
  'a player is in one team of a room');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set status = 'awaiting_approval' where id = pg_temp.d(10)$q$)
    = '23514/friend_duels_full_to_advance',
  'a team room with 6 players of 24 is not complete');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duel_members
    set team_id = pg_temp.t(2)
    where duel_id = pg_temp.d(10) and user_id = pg_temp.u(3)$q$)
    = '23514/friend_duel_members_identity_kept',
  'a player never changes team');

-- The other three teams. The last team starts WITHOUT its leader (player 20):
-- 24 players, every team of 6, but one team is not led by one of its own.
insert into gamification.friend_duel_members (duel_id, user_id, team_id)
select pg_temp.d(10), pg_temp.u(i),
       case when i between 8 and 13 then pg_temp.t(2)
            else pg_temp.t(3) end
  from generate_series(8, 19) as i;
insert into gamification.friend_duel_members (duel_id, user_id, team_id)
select pg_temp.d(10), pg_temp.u(i), pg_temp.t(4)
  from generate_series(21, 26) as i;

select pg_temp.check(
  (select count(*) = 24 from gamification.friend_duel_members
    where duel_id = pg_temp.d(10)),
  'the room has its 24 players');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_members
    (duel_id, user_id, team_id)
    values (pg_temp.d(10), pg_temp.u(27), pg_temp.t(4))$q$)
    = '23514/friend_duel_members_room_full',
  'no player joins a team room above its size');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set status = 'awaiting_approval' where id = pg_temp.d(10)$q$)
    = '23514/friend_duels_teams_full_to_advance',
  'a team that does not hold its own leader keeps the room gathering');

-- The leader takes the place of a player: the room is complete.
delete from gamification.friend_duel_members
 where duel_id = pg_temp.d(10) and user_id = pg_temp.u(26);
insert into gamification.friend_duel_members (duel_id, user_id, team_id)
values (pg_temp.d(10), pg_temp.u(20), pg_temp.t(4));

update gamification.friend_duels
   set status = 'awaiting_approval' where id = pg_temp.d(10);

select pg_temp.check(
  (select status = 'awaiting_approval'
     from gamification.friend_duels where id = pg_temp.d(10)),
  'a room of 4 full teams, each led by one of its players, waits for approval');

-- ---------------------------------------------------------------------------
-- A room that no longer gathers keeps its teams (room d(10))
-- ---------------------------------------------------------------------------
select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_teams
    (id, duel_id, leader_id, name)
    values (pg_temp.t(90), pg_temp.d(10), pg_temp.u(26), 'Late')$q$)
    = '23514/friend_duel_teams_while_gathering',
  'no team is opened in a room that waits for approval');

select pg_temp.check(
  pg_temp.refusal($q$delete from gamification.friend_duel_teams
    where id = pg_temp.t(4)$q$)
    = '23514/friend_duel_teams_delete_while_gathering',
  'no team leaves a room that waits for approval');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_members
    (duel_id, user_id, team_id)
    values (pg_temp.d(10), pg_temp.u(27), pg_temp.t(1))$q$)
    = '23514/friend_duel_members_while_gathering',
  'no player joins a team of a room that waits for approval');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duel_teams
    set leader_id = pg_temp.u(3) where id = pg_temp.t(1)$q$)
    = '23514/friend_duel_teams_identity_kept',
  'a team never changes its leader');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duel_teams
    set duel_id = pg_temp.d(12) where id = pg_temp.t(1)$q$)
    = '23514/friend_duel_teams_identity_kept',
  'a team never changes its room');

-- ---------------------------------------------------------------------------
-- Seats and round order (room d(10))
-- ---------------------------------------------------------------------------
select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duel_members
    set slot = 0
    where duel_id = pg_temp.d(10) and user_id = pg_temp.u(2)$q$)
    = '23514/friend_duel_members_no_seat_in_team_room',
  'the players of a team room have no seat of their own');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duel_teams
    set slot = 4 where id = pg_temp.t(1)$q$)
    = '23514/friend_duel_teams_slot_in_count',
  'a seat outside the number of teams is refused');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duel_teams
    set slot = -1 where id = pg_temp.t(1)$q$)
    = '23514/friend_duel_teams_slot_nonneg',
  'a negative team seat is refused');

update gamification.friend_duel_teams set slot = 0 where id = pg_temp.t(1);

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duel_teams
    set slot = 0 where id = pg_temp.t(2)$q$)
    = '23505/friend_duel_teams_duel_slot_uniq',
  'two teams of a room never share a seat');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duel_teams
    set slot = 1 where id = pg_temp.t(1)$q$)
    = '23514/friend_duel_teams_slot_kept',
  'the seat of a team, once drawn, is fixed');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set status = 'running', approved_by = pg_temp.u(32), approved_at = now()
    where id = pg_temp.d(10)$q$)
    = '23514/friend_duels_drawn_to_run',
  'a room does not run before every team has its seat');

update gamification.friend_duel_teams set slot = 1 where id = pg_temp.t(2);
update gamification.friend_duel_teams set slot = 2 where id = pg_temp.t(3);
update gamification.friend_duel_teams set slot = 3 where id = pg_temp.t(4);

select pg_temp.check(
  (select count(slot) = 4 and min(slot) = 0 and max(slot) = 3
          and count(distinct slot) = 4
     from gamification.friend_duel_teams where duel_id = pg_temp.d(10)),
  'the draw gives every team its own seat from 0 to 3');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set status = 'running', approved_by = pg_temp.u(32), approved_at = now()
    where id = pg_temp.d(10)$q$)
    = '23514/friend_duels_turns_to_run',
  'a team room does not run without its round order');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set turns = array[1, 2]::smallint[] where id = pg_temp.d(10)$q$)
    = '23514/friend_duels_turns_order',
  'a round order of 2 turns is refused for 4 teams');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set turns = array[1, 2, 2]::smallint[] where id = pg_temp.d(10)$q$)
    = '23514/friend_duels_turns_order',
  'a round order that repeats a turn is refused');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set turns = array[1, 2, 4]::smallint[] where id = pg_temp.d(10)$q$)
    = '23514/friend_duels_turns_order',
  'a round order with a turn outside 1..3 is refused');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set turns = (select array_agg(g::smallint)
                   from generate_series(1, 23) as g)
    where id = pg_temp.d(10)$q$)
    = '23514/friend_duels_turns_order',
  'the round order is as long as the teams, not as the players');

update gamification.friend_duels
   set turns = array[2, 3, 1]::smallint[] where id = pg_temp.d(10);

update gamification.friend_duels
   set status = 'running', approved_by = pg_temp.u(32), approved_at = now()
 where id = pg_temp.d(10);

select pg_temp.check(
  (select status = 'running' and approved_at is not null
     from gamification.friend_duels where id = pg_temp.d(10)),
  'an approved team room runs');

select pg_temp.check(
  pg_temp.refusal($q$delete from gamification.friend_duel_teams
    where id = pg_temp.t(4)$q$)
    = '23514/friend_duel_teams_delete_while_gathering',
  'no team leaves a running room');

-- ---------------------------------------------------------------------------
-- The room of 2 teams (d(12)): the organizer leads a team, a team is
-- disbanded while the room gathers, one round, then the final
-- ---------------------------------------------------------------------------
insert into gamification.friend_duel_teams (id, duel_id, leader_id, name)
values (pg_temp.t(11), pg_temp.d(12), pg_temp.u(9), 'Red'),
       (pg_temp.t(12), pg_temp.d(12), pg_temp.u(15), 'Blue');
insert into gamification.friend_duel_members (duel_id, user_id, team_id)
select pg_temp.d(12), pg_temp.u(i),
       case when i between 9 and 14 then pg_temp.t(11)
            else pg_temp.t(12) end
  from generate_series(9, 20) as i;

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set status = 'awaiting_approval' where id = pg_temp.d(12)$q$)
    = '23514/friend_duels_creator_leads_team',
  'a room whose organizer leads none of its teams keeps gathering');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duel_teams
    set slot = 0 where id = pg_temp.t(11)$q$)
    = '23514/friend_duel_teams_draw_at_approval',
  'a team seat is not drawn in a room that is still gathering');

-- A team is disbanded while the room gathers: its players leave with it.
delete from gamification.friend_duel_teams where id = pg_temp.t(11);

select pg_temp.check(
  (select count(*) = 6 and bool_and(team_id = pg_temp.t(12))
     from gamification.friend_duel_members where duel_id = pg_temp.d(12)),
  'a disbanded team takes its players out of the room, no one else');

-- The organizer (player 4) opens the new team and gathers it.
insert into gamification.friend_duel_teams (id, duel_id, leader_id, name)
values (pg_temp.t(13), pg_temp.d(12), pg_temp.u(4), 'Red');
insert into gamification.friend_duel_members (duel_id, user_id, team_id)
select pg_temp.d(12), pg_temp.u(i), pg_temp.t(13)
  from unnest(array[4, 9, 10, 11, 12, 13]) as i;

update gamification.friend_duels
   set status = 'awaiting_approval' where id = pg_temp.d(12);

select pg_temp.check(
  (select status = 'awaiting_approval'
     from gamification.friend_duels where id = pg_temp.d(12)),
  'a room of 2 full teams, one led by its organizer, waits for approval');

update gamification.friend_duel_teams set slot = 0 where id = pg_temp.t(13);
update gamification.friend_duel_teams set slot = 1 where id = pg_temp.t(12);

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set turns = array[1, 2]::smallint[] where id = pg_temp.d(12)$q$)
    = '23514/friend_duels_turns_order',
  'two teams play one round: a round order of 2 turns is refused');

update gamification.friend_duels
   set turns = array[1]::smallint[] where id = pg_temp.d(12);
update gamification.friend_duels
   set status = 'running', approved_by = pg_temp.u(32), approved_at = now()
 where id = pg_temp.d(12);

select pg_temp.check(
  (select status = 'running' and turns = array[1]::smallint[]
     from gamification.friend_duels where id = pg_temp.d(12)),
  'two teams play one round, then the final');

-- ---------------------------------------------------------------------------
-- The champion of a team room (d(10))
-- ---------------------------------------------------------------------------
update gamification.friend_duels set status = 'final'
 where id = pg_temp.d(10);

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set status = 'finished' where id = pg_temp.d(10)$q$)
    = '23514/friend_duels_champion_chk',
  'a finished team room has a champion');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set status = 'finished', champion_id = pg_temp.u(2)
    where id = pg_temp.d(10)$q$)
    = '23514/friend_duels_champion_mode_chk',
  'the champion of a team room is a team, not a player');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set status = 'finished', champion_team_id = pg_temp.t(12)
    where id = pg_temp.d(10)$q$)
    = '23514/friend_duels_champion_is_team',
  'the champion team is a team of the room');

update gamification.friend_duels
   set status = 'finished', champion_team_id = pg_temp.t(1)
 where id = pg_temp.d(10);

select pg_temp.check(
  (select status = 'finished' and champion_team_id = pg_temp.t(1)
          and champion_id is null
     from gamification.friend_duels where id = pg_temp.d(10)),
  'a finished team room keeps its champion team');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set champion_team_id = pg_temp.t(2) where id = pg_temp.d(10)$q$)
    = '23514/friend_duels_champion_team_kept',
  'the champion team never changes');

-- ---------------------------------------------------------------------------
-- Deleting a group takes its team room with it (room d(20), group B)
-- ---------------------------------------------------------------------------
insert into gamification.friend_duels
  (id, group_id, creator_id, name, size, mode, team_size)
values (pg_temp.d(20), pg_temp.g(2), pg_temp.u(30), 'Group B Cup', 12,
        'teams', 6);
insert into gamification.friend_duel_teams (id, duel_id, leader_id, name)
values (pg_temp.t(21), pg_temp.d(20), pg_temp.u(19), 'B One'),
       (pg_temp.t(22), pg_temp.d(20), pg_temp.u(30), 'B Two');
insert into gamification.friend_duel_members (duel_id, user_id, team_id)
select pg_temp.d(20), pg_temp.u(i),
       case when i between 19 and 24 then pg_temp.t(21)
            else pg_temp.t(22) end
  from generate_series(19, 30) as i;
update gamification.friend_duels set status = 'awaiting_approval'
 where id = pg_temp.d(20);
insert into gamification.friend_duel_actions (duel_id, action, actor_id)
values (pg_temp.d(20), 'created', pg_temp.u(30));

delete from "group".groups where id = pg_temp.g(2);

select pg_temp.check(
  (select count(*) = 0 from gamification.friend_duels
    where id = pg_temp.d(20))
  and (select count(*) = 0 from gamification.friend_duel_teams
        where duel_id = pg_temp.d(20))
  and (select count(*) = 0 from gamification.friend_duel_members
        where duel_id = pg_temp.d(20)),
  'deleting a group takes its team room, its teams and its players with it');

select pg_temp.check(
  (select count(*) = 1 from gamification.friend_duel_actions
    where duel_id = pg_temp.d(20)),
  'the log of a deleted team room stays');

-- ---------------------------------------------------------------------------
-- Server-only, and the migration recorded itself
-- ---------------------------------------------------------------------------
select pg_temp.check(
  (select relrowsecurity from pg_class
    where oid = 'gamification.friend_duel_teams'::regclass)
  and not exists (
    select 1
      from unnest(array['anon', 'authenticated']) as r,
           unnest(array['select', 'insert', 'update', 'delete']) as p
     where has_table_privilege(r::name, 'gamification.friend_duel_teams', p)),
  'the teams table is server-only: RLS on, nothing granted to anon or '
  'authenticated');

select pg_temp.check(
  not exists (
    select 1
      from unnest(array[
             'gamification.check_friend_duel_update()',
             'gamification.check_friend_duel_member_insert()',
             'gamification.check_friend_duel_member_update()',
             'gamification.check_friend_duel_team_insert()',
             'gamification.check_friend_duel_team_update()',
             'gamification.check_friend_duel_team_delete()']) as f,
           unnest(array['anon', 'authenticated']) as r
     where has_function_privilege(r::name, f, 'execute')),
  'the guard functions are not open to anon or authenticated');

select pg_temp.check(
  (select count(*) = 1 from ops.applied_migrations
    where version = '0242_friend_duel_teams'),
  'the migration recorded itself');

rollback;
