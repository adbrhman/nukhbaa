-- End-to-end test for migration 0240: the champion of a friend duel room. Only
-- a finished room has one, he is one of its players, and he never changes; the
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
  select ('00000000-0240-4000-8235-' || lpad(n::text, 12, '0'))::uuid
$$;
create function pg_temp.d(n integer) returns uuid
language sql immutable as $$
  select ('00000000-0240-4000-8236-' || lpad(n::text, 12, '0'))::uuid
$$;
create function pg_temp.g(n integer) returns uuid
language sql immutable as $$
  select ('00000000-0240-4000-8237-' || lpad(n::text, 12, '0'))::uuid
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
select pg_temp.u(i), 'fc' || i || '@t.io', now()
  from generate_series(1, 10) as i;
insert into auth.users (id, email, email_confirmed_at)
values (pg_temp.u(22), 'fc22@t.io', now());
insert into identity.users (id, email, display_name)
select pg_temp.u(i), 'fc' || i || '@t.io', 'Player ' || i
  from generate_series(1, 10) as i;
insert into identity.users (id, email, display_name, role)
values (pg_temp.u(22), 'fc22@t.io', 'App Owner', 'admin');

insert into "group".groups (id, owner_id, name, invite_code)
values (pg_temp.g(1), pg_temp.u(1), 'Group A', 'FD240AAAAA');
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
       and column_name = 'champion_id'
       and data_type = 'uuid' and is_nullable = 'YES'),
  'friend_duels has a nullable uuid column champion_id');

insert into gamification.friend_duels (id, group_id, creator_id, name, size)
values (pg_temp.d(1), pg_temp.g(1), pg_temp.u(1), 'Room One', 10);

select pg_temp.check(
  (select champion_id is null from gamification.friend_duels
    where id = pg_temp.d(1)),
  'a room is born without a champion');

select pg_temp.review(pg_temp.d(1));
update gamification.friend_duels
   set turns = array[3, 1, 4, 9, 2, 6, 5, 8, 7]::smallint[],
       status = 'running', approved_by = pg_temp.u(22), approved_at = now()
 where id = pg_temp.d(1);

-- ---------------------------------------------------------------------------
-- Only a finished room has a champion
-- ---------------------------------------------------------------------------
select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set champion_id = pg_temp.u(2) where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_champion_chk',
  'a running room has no champion');

update gamification.friend_duels set status = 'final'
 where id = pg_temp.d(1);

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set status = 'finished' where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_champion_chk',
  'a room does not finish without a champion');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set status = 'finished', champion_id = pg_temp.u(22)
    where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_champion_is_player',
  'the champion is one of the players');

update gamification.friend_duels
   set status = 'finished', champion_id = pg_temp.u(2)
 where id = pg_temp.d(1);

select pg_temp.check(
  (select status = 'finished' and champion_id = pg_temp.u(2)
     from gamification.friend_duels where id = pg_temp.d(1)),
  'a room finishes with its champion');

-- ---------------------------------------------------------------------------
-- Written once
-- ---------------------------------------------------------------------------
select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set champion_id = pg_temp.u(3) where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_champion_kept',
  'a champion is not replaced');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set champion_id = null where id = pg_temp.d(1)$q$)
    = '23514/friend_duels_champion_kept',
  'a champion is not cleared');

select pg_temp.check(
  pg_temp.refusal($q$update gamification.friend_duels
    set deleted_at = now() where id = pg_temp.d(1)$q$) = 'none',
  'a finished room is still marked deleted');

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
    where version = '0240_friend_duel_champion'),
  'the migration recorded itself');

rollback;
