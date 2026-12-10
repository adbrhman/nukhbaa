-- End-to-end test for migration 0236: the secret round order of a friend duel
-- room. The order is a permutation of 1 .. size - 1, set once while the owner
-- reviews the room (before approving it or in the same update), never changed
-- or cleared, never set at another time; a room does not run without one; the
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

create function pg_temp.u(n integer) returns uuid
language sql immutable as $$
  select ('00000000-0236-4000-8235-' || lpad(n::text, 12, '0'))::uuid
$$;
create function pg_temp.d(n integer) returns uuid
language sql immutable as $$
  select ('00000000-0236-4000-8236-' || lpad(n::text, 12, '0'))::uuid
$$;
create function pg_temp.g(n integer) returns uuid
language sql immutable as $$
  select ('00000000-0236-4000-8237-' || lpad(n::text, 12, '0'))::uuid
$$;

-- A full room of ten, waiting for approval, its seats drawn.
create function pg_temp.review(room uuid) returns void
language plpgsql as $$
begin
  insert into gamification.friend_duel_members (duel_id, user_id)
  select room, pg_temp.u(i) from generate_series(1, 10) as i;
  update gamification.friend_duels
     set status = 'awaiting_approval' where id = room;
  update gamification.friend_duel_members m
     set slot = s.n
    from (select user_id,
                 (row_number() over (order by user_id) - 1)::smallint as n
            from gamification.friend_duel_members
           where duel_id = room) s
   where m.duel_id = room
     and m.user_id = s.user_id;
end $$;

-- Players 1 to 10 are in the group, player 22 is the owner of the app.
insert into auth.users (id, email, email_confirmed_at)
select pg_temp.u(i), 'ft' || i || '@t.io', now()
  from generate_series(1, 10) as i;
insert into auth.users (id, email, email_confirmed_at)
values (pg_temp.u(22), 'ft22@t.io', now());
insert into identity.users (id, email, display_name)
select pg_temp.u(i), 'ft' || i || '@t.io', 'Player ' || i
  from generate_series(1, 10) as i;
insert into identity.users (id, email, display_name, role)
values (pg_temp.u(22), 'ft22@t.io', 'App Owner', 'admin');

insert into "group".groups (id, owner_id, name, invite_code)
values (pg_temp.g(1), pg_temp.u(1), 'Group A', 'FD236AAAAA');
insert into "group".group_memberships (id, group_id, user_id, role)
select gen_random_uuid(), pg_temp.g(1), pg_temp.u(i),
       (case when i = 1 then 'owner' else 'member' end)::"group".group_role
  from generate_series(1, 10) as i;

-- ---------------------------------------------------------------------------
-- The column
-- ---------------------------------------------------------------------------
select pg_temp.check(
  exists (
    select 1 from information_schema.columns
     where table_schema = 'gamification' and table_name = 'friend_duels'
       and column_name = 'turns'
       and data_type = 'ARRAY' and udt_name = '_int2'
       and is_nullable = 'YES'),
  'friend_duels has a nullable smallint[] column turns');

insert into gamification.friend_duels (id, group_id, creator_id, name, size)
values (pg_temp.d(1), pg_temp.g(1), pg_temp.u(1), 'Room One', 10),
       (pg_temp.d(2), pg_temp.g(1), pg_temp.u(2), 'Room Two', 10),
       (pg_temp.d(3), pg_temp.g(1), pg_temp.u(3), 'Room Three', 10);

select pg_temp.check(
  (select bool_and(turns is null) from gamification.friend_duels),
  'a room is born without a round order');

-- ---------------------------------------------------------------------------
-- Not while the room gathers
-- ---------------------------------------------------------------------------
select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set turns = array[3, 1, 4, 9, 2, 6, 5, 8, 7]::smallint[]
    where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_turns_at_approval',
  'the round order is not drawn while the room gathers');

select pg_temp.review(pg_temp.d(1));
select pg_temp.review(pg_temp.d(2));
select pg_temp.review(pg_temp.d(3));

-- ---------------------------------------------------------------------------
-- A round order is a permutation of 1 .. size - 1
-- ---------------------------------------------------------------------------
select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set turns = array[3, 1, 4, 9, 2, 6, 5, 8]::smallint[]
    where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_turns_order',
  'a round order too short for the room is refused');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set turns = array[3, 1, 4, 9, 2, 6, 5, 8, 7, 1]::smallint[]
    where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_turns_order',
  'a round order too long for the room is refused');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set turns = '{}'::smallint[]
    where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_turns_order',
  'an empty round order is refused');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set turns = array[3, 1, 4, 9, 2, 6, 5, 8, 8]::smallint[]
    where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_turns_order',
  'a round order that repeats a turn is refused');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set turns = array[0, 1, 2, 3, 4, 5, 6, 7, 8]::smallint[]
    where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_turns_order',
  'a round order that starts at turn 0 is refused');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set turns = array[1, 2, 3, 4, 5, 6, 7, 8, 10]::smallint[]
    where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_turns_order',
  'a round order with a turn past size - 1 is refused');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set turns = array[1, 2, 3, 4, 5, 6, 7, 8, null]::smallint[]
    where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_turns_order',
  'a round order with a null turn is refused');

select pg_temp.check(
  (select turns is null from gamification.friend_duels
    where id = pg_temp.d(1)),
  'a refused round order leaves the room as it was');

-- ---------------------------------------------------------------------------
-- No round order, no running room
-- ---------------------------------------------------------------------------
select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set status = 'running', approved_by = pg_temp.u(22), approved_at = now()
    where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_turns_to_run',
  'a room does not run before its round order is drawn');

-- ---------------------------------------------------------------------------
-- Set once, at review
-- ---------------------------------------------------------------------------
update gamification.friend_duels
   set turns = array[3, 1, 4, 9, 2, 6, 5, 8, 7]::smallint[]
 where id = pg_temp.d(1);

select pg_temp.check(
  (select turns = array[3, 1, 4, 9, 2, 6, 5, 8, 7]::smallint[]
          and status = 'awaiting_approval'
     from gamification.friend_duels where id = pg_temp.d(1)),
  'the round order is kept while the room waits for approval');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set turns = array[1, 2, 3, 4, 5, 6, 7, 8, 9]::smallint[]
    where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_turns_kept',
  'a round order, once drawn, is fixed');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set turns = null where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_turns_kept',
  'a round order is not cleared');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set name = 'Renamed'
    where id = pg_temp.d(1)$q$) = 'none',
  'an update that leaves the round order alone is not refused');

update gamification.friend_duels
   set status = 'running', approved_by = pg_temp.u(22), approved_at = now()
 where id = pg_temp.d(1);

select pg_temp.check(
  (select status = 'running'
          and turns = array[3, 1, 4, 9, 2, 6, 5, 8, 7]::smallint[]
     from gamification.friend_duels where id = pg_temp.d(1)),
  'a room runs with the round order drawn at review');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set turns = array[1, 2, 3, 4, 5, 6, 7, 8, 9]::smallint[]
    where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_turns_kept',
  'a running room keeps its round order');

-- ---------------------------------------------------------------------------
-- Drawn in the same update that approves the room
-- ---------------------------------------------------------------------------
update gamification.friend_duels
   set turns = array[9, 8, 7, 6, 5, 4, 3, 2, 1]::smallint[],
       status = 'running', approved_by = pg_temp.u(22), approved_at = now()
 where id = pg_temp.d(2);

select pg_temp.check(
  (select status = 'running'
          and turns = array[9, 8, 7, 6, 5, 4, 3, 2, 1]::smallint[]
     from gamification.friend_duels where id = pg_temp.d(2)),
  'the round order may be drawn in the update that approves the room');

-- ---------------------------------------------------------------------------
-- Not when the room is turned away or sent back
-- ---------------------------------------------------------------------------
select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set turns = array[3, 1, 4, 9, 2, 6, 5, 8, 7]::smallint[],
        status = 'rejected'
    where id = pg_temp.d(3)$q$)
    = '23514/friend_duels_turns_at_approval',
  'a rejected room is not given a round order');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set turns = array[3, 1, 4, 9, 2, 6, 5, 8, 7]::smallint[],
        status = 'cancelled'
    where id = pg_temp.d(3)$q$)
    = '23514/friend_duels_turns_at_approval',
  'a cancelled room is not given a round order');

select pg_temp.check(
  (select turns is null and status = 'awaiting_approval'
     from gamification.friend_duels where id = pg_temp.d(3)),
  'a room turned down stays as it was');

-- ---------------------------------------------------------------------------
-- Server-only, and recorded
-- ---------------------------------------------------------------------------
select pg_temp.check(
  not exists (
    select 1
      from unnest(array['anon', 'authenticated']) as r
     where has_function_privilege(
             r::name, 'gamification.check_friend_duel_update()', 'execute')
        or has_table_privilege(r::name, 'gamification.friend_duels', 'select')),
  'the guard and the table are not open to anon or authenticated');

select pg_temp.check(
  (select count(*) = 1 from ops.applied_migrations
    where version = '0236_friend_duel_turns'),
  'the migration recorded itself');

rollback;
