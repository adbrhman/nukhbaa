-- End-to-end test for migration 0235: friend duel rooms. A room is born
-- gathering, by a member of its group, 10 to 20 players (even); a player
-- joins only a gathering room of his group, once, below the size; a room
-- moves only forward, is full to leave gathering and has every seat drawn to
-- run; a seat is set once, at review; a creator has one unfinished room; the
-- log is append-only and outlives a deleted group; the tables are
-- server-only; the migration recorded itself. Rolled back at the end, so it
-- can run any number of times on the same database.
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

-- Players, rooms and groups of this test, by number.
create function pg_temp.u(n integer) returns uuid
language sql immutable as $$
  select ('00000000-0235-4000-8235-' || lpad(n::text, 12, '0'))::uuid
$$;
create function pg_temp.d(n integer) returns uuid
language sql immutable as $$
  select ('00000000-0235-4000-8236-' || lpad(n::text, 12, '0'))::uuid
$$;
create function pg_temp.g(n integer) returns uuid
language sql immutable as $$
  select ('00000000-0235-4000-8237-' || lpad(n::text, 12, '0'))::uuid
$$;

-- Players 1 to 20 are in group A, player 21 is in no group, player 22 is the
-- owner of the app (the approver). Group B has players 2 (its owner) and 1.
insert into auth.users (id, email, email_confirmed_at)
select pg_temp.u(i), 'fd' || i || '@t.io', now()
  from generate_series(1, 22) as i;
insert into identity.users (id, email, display_name)
select pg_temp.u(i), 'fd' || i || '@t.io', 'Player ' || i
  from generate_series(1, 21) as i;
insert into identity.users (id, email, display_name, role)
values (pg_temp.u(22), 'fd22@t.io', 'App Owner', 'admin');

insert into "group".groups (id, owner_id, name, invite_code) values
  (pg_temp.g(1), pg_temp.u(1), 'Group A', 'FD235AAAAA'),
  (pg_temp.g(2), pg_temp.u(2), 'Group B', 'FD235BBBBB');
insert into "group".group_memberships (id, group_id, user_id, role)
select gen_random_uuid(), pg_temp.g(1), pg_temp.u(i),
       (case when i = 1 then 'owner' else 'member' end)::"group".group_role
  from generate_series(1, 20) as i;
insert into "group".group_memberships (id, group_id, user_id, role) values
  (gen_random_uuid(), pg_temp.g(2), pg_temp.u(2), 'owner'),
  (gen_random_uuid(), pg_temp.g(2), pg_temp.u(1), 'member');

-- ---------------------------------------------------------------------------
-- Creating a room
-- ---------------------------------------------------------------------------
insert into gamification.friend_duels (id, group_id, creator_id, name, size)
values (pg_temp.d(1), pg_temp.g(1), pg_temp.u(1), 'Room One', 10);

select pg_temp.check(
  (select status = 'gathering'
          and size = 10
          and approved_by is null and approved_at is null
          and suspended_at is null and deleted_at is null
          and created_at is not null and updated_at is not null
          and group_id = pg_temp.g(1) and creator_id = pg_temp.u(1)
     from gamification.friend_duels where id = pg_temp.d(1)),
  'a room is born gathering, with its group, creator and size');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size)
    values (pg_temp.d(90), pg_temp.g(1), pg_temp.u(3), 'Small', 8)$q$)
    = '23514/friend_duels_size_chk',
  'a room of 8 is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size)
    values (pg_temp.d(90), pg_temp.g(1), pg_temp.u(3), 'Odd', 11)$q$)
    = '23514/friend_duels_size_chk',
  'a room of an odd size is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size)
    values (pg_temp.d(90), pg_temp.g(1), pg_temp.u(3), 'Big', 22)$q$)
    = '23514/friend_duels_size_chk',
  'a room of 22 is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size)
    values (pg_temp.d(90), pg_temp.g(1), pg_temp.u(3), '   ', 10)$q$)
    = '23514/friend_duels_name_len_chk',
  'a room whose name is blanks is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size)
    values (pg_temp.d(90), pg_temp.g(1), pg_temp.u(3), repeat('x', 81), 10)$q$)
    = '23514/friend_duels_name_len_chk',
  'a room name of 81 characters is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size)
    values (pg_temp.d(90), pg_temp.g(1), pg_temp.u(3), null, 10)$q$)
    like '23502/%',
  'a room without a name is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size, status)
    values (pg_temp.d(90), pg_temp.g(1), pg_temp.u(3), 'Early', 10,
            'running')$q$)
    = '23514/friend_duels_born_gathering',
  'a room is not born running');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size)
    values (pg_temp.d(90), pg_temp.g(1), pg_temp.u(21), 'Stranger', 10)$q$)
    = '23514/friend_duels_creator_in_group',
  'a player of no group cannot open a room in it');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size)
    values (pg_temp.d(91), pg_temp.g(2), pg_temp.u(1), 'Second', 10)$q$)
    = '23505/friend_duels_one_open_per_creator',
  'a creator with an unfinished room cannot open another, in any group');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size)
    values (pg_temp.d(2), pg_temp.g(2), pg_temp.u(2), 'Room Two', 20)$q$)
    = 'none',
  'a room of 20, of another creator in another group, is kept');

-- ---------------------------------------------------------------------------
-- Joining
-- ---------------------------------------------------------------------------
insert into gamification.friend_duel_members (duel_id, user_id)
select pg_temp.d(1), pg_temp.u(i) from generate_series(1, 9) as i;

select pg_temp.check(
  (select count(*) = 9 and count(slot) = 0 and min(joined_at) is not null
     from gamification.friend_duel_members where duel_id = pg_temp.d(1)),
  'players join with no seat yet');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_members
    (duel_id, user_id) values (pg_temp.d(1), pg_temp.u(21))$q$)
    = '23514/friend_duel_members_in_group',
  'a player of another group cannot join');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_members
    (duel_id, user_id) values (pg_temp.d(1), pg_temp.u(1))$q$)
    = '23505/friend_duel_members_pkey',
  'a player joins a room once');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_members
    (duel_id, user_id, slot) values (pg_temp.d(1), pg_temp.u(10), 0)$q$)
    = '23514/friend_duel_members_drawn_later',
  'a player cannot take a seat when he joins');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_members
    (duel_id, user_id) values (pg_temp.d(99), pg_temp.u(10))$q$)
    = '23503/friend_duel_members_duel_id_fkey',
  'a player joins a room that exists');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set status = 'awaiting_approval' where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_full_to_advance',
  'a room of 9 players of 10 is not complete');

insert into gamification.friend_duel_members (duel_id, user_id)
values (pg_temp.d(1), pg_temp.u(10));

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_members
    (duel_id, user_id) values (pg_temp.d(1), pg_temp.u(11))$q$)
    = '23514/friend_duel_members_room_full',
  'no player joins above the size');

-- ---------------------------------------------------------------------------
-- Full, review, draw, approval
-- ---------------------------------------------------------------------------
update gamification.friend_duels
   set status = 'awaiting_approval' where id = pg_temp.d(1);

select pg_temp.check(
  (select status = 'awaiting_approval'
     from gamification.friend_duels where id = pg_temp.d(1)),
  'a full room waits for approval');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_members
    (duel_id, user_id) values (pg_temp.d(1), pg_temp.u(11))$q$)
    = '23514/friend_duel_members_while_gathering',
  'no player joins a room that waits for approval');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set status = 'final' where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_status_order',
  'a room does not skip to the final');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set status = 'running', approved_by = pg_temp.u(22), approved_at = now()
    where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_drawn_to_run',
  'a room does not run before its seats are drawn');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duel_members
    set slot = 10 where duel_id = pg_temp.d(1) and user_id = pg_temp.u(1)$q$)
    = '23514/friend_duel_members_slot_in_size',
  'a seat outside the room is refused');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duel_members
    set slot = -1 where duel_id = pg_temp.d(1) and user_id = pg_temp.u(1)$q$)
    = '23514/friend_duel_members_slot_nonneg',
  'a negative seat is refused');

-- The draw: one seat for each player, 0 to 9.
update gamification.friend_duel_members m
   set slot = s.n
  from (select user_id,
               (row_number() over (order by user_id) - 1)::smallint as n
          from gamification.friend_duel_members
         where duel_id = pg_temp.d(1)) s
 where m.duel_id = pg_temp.d(1)
   and m.user_id = s.user_id;

select pg_temp.check(
  (select count(slot) = 10 and min(slot) = 0 and max(slot) = 9
          and count(distinct slot) = 10
     from gamification.friend_duel_members where duel_id = pg_temp.d(1)),
  'the draw gives every player his own seat from 0 to 9');

-- 0236: the round order is drawn with the seats.
update gamification.friend_duels
   set turns = array[3, 1, 4, 9, 2, 6, 5, 8, 7]::smallint[]
 where id = pg_temp.d(1);

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duel_members
    set slot = 5 where duel_id = pg_temp.d(1) and user_id = pg_temp.u(1)$q$)
    = '23514/friend_duel_members_slot_kept',
  'a seat, once drawn, is fixed');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duel_members
    set user_id = pg_temp.u(11)
    where duel_id = pg_temp.d(1) and user_id = pg_temp.u(1)$q$)
    = '23514/friend_duel_members_identity_kept',
  'a seat does not pass to another player');

-- Seats are drawn while the owner reviews, not while the room gathers.
insert into gamification.friend_duel_members (duel_id, user_id)
values (pg_temp.d(2), pg_temp.u(2));
select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duel_members
    set slot = 0 where duel_id = pg_temp.d(2)$q$)
    = '23514/friend_duel_members_draw_at_approval',
  'a seat is not drawn in a room that is still gathering');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set approved_by = pg_temp.u(22) where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_approval_chk',
  'who approved and when are set together');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set status = 'running' where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_approved_state_chk',
  'a running room says who approved it and when');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set size = 12 where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_identity_kept',
  'the size of a room never changes');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set creator_id = pg_temp.u(2) where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_identity_kept',
  'the creator of a room never changes');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set group_id = pg_temp.g(2) where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_identity_kept',
  'the group of a room never changes');

-- Approval.
update gamification.friend_duels
   set status = 'running', approved_by = pg_temp.u(22), approved_at = now()
 where id = pg_temp.d(1);

select pg_temp.check(
  (select status = 'running'
          and approved_by = pg_temp.u(22) and approved_at is not null
     from gamification.friend_duels where id = pg_temp.d(1)),
  'an approved room runs, with who approved it and when');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_members
    (duel_id, user_id) values (pg_temp.d(1), pg_temp.u(11))$q$)
    = '23514/friend_duel_members_while_gathering',
  'no player joins a running room');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size)
    values (pg_temp.d(92), pg_temp.g(2), pg_temp.u(1), 'Third', 10)$q$)
    = '23505/friend_duels_one_open_per_creator',
  'a running room still counts as unfinished for its creator');

-- Forward only, to the end.
update gamification.friend_duels set status = 'final'
 where id = pg_temp.d(1);

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set status = 'running' where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_status_order',
  'a room in the final does not go back to running');

update gamification.friend_duels
   set status = 'finished',
       champion_id = (select m.user_id from gamification.friend_duel_members m
                       where m.duel_id = pg_temp.d(1)
                       order by m.user_id limit 1)
 where id = pg_temp.d(1);

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set status = 'gathering' where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_status_order',
  'a finished room does not start again');

-- Suspended and deleted are marks, not statuses; nothing is removed.
update gamification.friend_duels set suspended_at = now()
 where id = pg_temp.d(1);
select pg_temp.check(
  (select suspended_at is not null and status = 'finished'
     from gamification.friend_duels where id = pg_temp.d(1)),
  'a suspended room keeps its status');
update gamification.friend_duels set suspended_at = null
 where id = pg_temp.d(1);
update gamification.friend_duels set deleted_at = now()
 where id = pg_temp.d(1);

select pg_temp.check(
  (select count(*) = 1 and count(deleted_at) = 1
     from gamification.friend_duels where id = pg_temp.d(1))
  and (select count(*) = 10
         from gamification.friend_duel_members
        where duel_id = pg_temp.d(1)),
  'a deleted room is only hidden: its row and its players stay');

-- ---------------------------------------------------------------------------
-- A creator is free again when his room is over, cancelled, rejected or
-- deleted
-- ---------------------------------------------------------------------------
insert into gamification.friend_duels (id, group_id, creator_id, name, size)
values (pg_temp.d(3), pg_temp.g(1), pg_temp.u(1), 'Room Three', 10);

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size)
    values (pg_temp.d(93), pg_temp.g(2), pg_temp.u(1), 'Again', 10)$q$)
    = '23505/friend_duels_one_open_per_creator',
  'a gathering room counts as unfinished for its creator');

update gamification.friend_duels set status = 'cancelled'
 where id = pg_temp.d(3);

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set status = 'gathering' where id = pg_temp.d(3)$q$)
    = '23514/friend_duels_status_order',
  'a cancelled room stays cancelled');

insert into gamification.friend_duels (id, group_id, creator_id, name, size)
values (pg_temp.d(4), pg_temp.g(1), pg_temp.u(1), 'Room Four', 10);
insert into gamification.friend_duel_members (duel_id, user_id)
select pg_temp.d(4), pg_temp.u(i) from generate_series(2, 11) as i;

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set status = 'rejected' where id = pg_temp.d(4)$q$)
    = '23514/friend_duels_status_order',
  'a room is rejected only once it waits for the owner');

update gamification.friend_duels set status = 'awaiting_approval'
 where id = pg_temp.d(4);

-- A player leaves a full room: it gathers again, then fills again.
delete from gamification.friend_duel_members
 where duel_id = pg_temp.d(4) and user_id = pg_temp.u(11);
update gamification.friend_duels set status = 'gathering'
 where id = pg_temp.d(4);
insert into gamification.friend_duel_members (duel_id, user_id)
values (pg_temp.d(4), pg_temp.u(11));
update gamification.friend_duels set status = 'awaiting_approval'
 where id = pg_temp.d(4);

select pg_temp.check(
  (select status = 'awaiting_approval'
     from gamification.friend_duels where id = pg_temp.d(4))
  and (select count(*) = 10
         from gamification.friend_duel_members
        where duel_id = pg_temp.d(4)),
  'a full room that lost a player gathers again and fills again');

update gamification.friend_duels set status = 'rejected'
 where id = pg_temp.d(4);

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set status = 'gathering' where id = pg_temp.d(4)$q$)
    = '23514/friend_duels_status_order',
  'a rejected room stays rejected');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duels
    (id, group_id, creator_id, name, size)
    values (pg_temp.d(5), pg_temp.g(1), pg_temp.u(1), 'Room Five', 10)$q$)
    = 'none',
  'a creator whose rooms are finished, cancelled, rejected or deleted '
  'opens a new one');

-- ---------------------------------------------------------------------------
-- The log
-- ---------------------------------------------------------------------------
insert into gamification.friend_duel_actions (duel_id, action, actor_id)
select pg_temp.d(1), a, pg_temp.u(1)
  from unnest(array['created', 'joined', 'left', 'filled', 'cancelled',
                    'approved', 'rejected', 'suspended', 'resumed',
                    'deleted']) as a;

select pg_temp.check(
  (select count(*) = 10 and min(occurred_at) is not null
          and count(distinct id) = 10
     from gamification.friend_duel_actions where duel_id = pg_temp.d(1)),
  'every kind of action is kept, with its time');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_actions
    (duel_id, action, actor_id)
    values (pg_temp.d(1), 'sneezed', pg_temp.u(1))$q$)
    = '23514/friend_duel_actions_action_check',
  'an unknown action is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_actions
    (duel_id, action, actor_id)
    values (pg_temp.d(99), 'created', pg_temp.u(1))$q$)
    = '23503/friend_duel_actions_duel_exists',
  'an action on a room that does not exist is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_actions
    (duel_id, action, actor_id)
    values (pg_temp.d(1), 'created', pg_temp.u(99))$q$)
    = '23503/friend_duel_actions_actor_id_fkey',
  'an action is by an existing account');

select pg_temp.check(
  pg_temp.refusal($q$insert into gamification.friend_duel_actions
    (duel_id, action, actor_id)
    values (pg_temp.d(1), 'created', null)$q$)
    like '23502/%',
  'an action without an account is refused');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duel_actions
    set action = 'left' where duel_id = pg_temp.d(1)$q$) like '23514/%',
  'a kept action is never altered');

select pg_temp.check(
  pg_temp.refusal($q$delete from gamification.friend_duel_actions$q$)
    like '23514/%',
  'a kept action is never deleted');

-- The log outlives the room: deleting a group takes its rooms and their
-- players with it, and leaves who did what.
insert into gamification.friend_duel_actions (duel_id, action, actor_id)
values (pg_temp.d(2), 'created', pg_temp.u(2));

delete from "group".groups where id = pg_temp.g(2);

select pg_temp.check(
  (select count(*) = 0 from gamification.friend_duels
    where id = pg_temp.d(2))
  and (select count(*) = 0 from gamification.friend_duel_members
        where duel_id = pg_temp.d(2)),
  'deleting a group takes its rooms and their players with it');

select pg_temp.check(
  (select count(*) = 1 from gamification.friend_duel_actions
    where duel_id = pg_temp.d(2)),
  'the log of a room outlives the room');

-- ---------------------------------------------------------------------------
-- Server-only, and the migration recorded itself
-- ---------------------------------------------------------------------------
select pg_temp.check(
  (select count(*) = 3 and bool_and(c.relrowsecurity)
     from pg_class c
    where c.oid in ('gamification.friend_duels'::regclass,
                    'gamification.friend_duel_members'::regclass,
                    'gamification.friend_duel_actions'::regclass))
  and not exists (
    select 1
      from unnest(array['gamification.friend_duels',
                        'gamification.friend_duel_members',
                        'gamification.friend_duel_actions']) as t,
           unnest(array['anon', 'authenticated']) as r,
           unnest(array['select', 'insert', 'update', 'delete']) as p
     where has_table_privilege(r::name, t, p)),
  'the tables are server-only: RLS on, nothing granted to anon or '
  'authenticated');

select pg_temp.check(
  not exists (
    select 1
      from unnest(array[
             'gamification.check_friend_duel_insert()',
             'gamification.check_friend_duel_update()',
             'gamification.check_friend_duel_member_insert()',
             'gamification.check_friend_duel_member_update()',
             'gamification.check_friend_duel_action_insert()',
             'gamification.reject_friend_duel_action_mutation()']) as f,
           unnest(array['anon', 'authenticated']) as r
     where has_function_privilege(r::name, f, 'execute')),
  'the guard functions are not open to anon or authenticated');

select pg_temp.check(
  (select count(*) = 1 from ops.applied_migrations
    where version = '0235_friend_duels'),
  'the migration recorded itself');

rollback;
