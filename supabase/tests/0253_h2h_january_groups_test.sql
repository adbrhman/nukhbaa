-- Migration 0253: groups 1 to 16 with nine elite groups. Rolled back at the end.
\set ON_ERROR_STOP on
begin;

create function pg_temp.u(n integer) returns uuid language sql immutable as $$
  select ('00000000-0253-4000-8253-0000000000' || lpad(n::text, 2, '0'))::uuid
$$;

-- The group at group_index n (division 1 is g(100)).
create function pg_temp.g(n integer) returns uuid language sql immutable as $$
  select ('c2530000-0000-4000-8000-000000000' || lpad(n::text, 3, '0'))::uuid
$$;

create function pg_temp.refused(stmt text, name text, label text)
returns void language plpgsql as $$
declare
  v_name text;
begin
  begin
    execute stmt;
  exception when others then
    get stacked diagnostics v_name = constraint_name;
    if v_name is distinct from name then
      raise exception 'FAILED: % (% %)', label, v_name, sqlerrm;
    end if;
    raise notice 'ok - %', label;
    return;
  end;
  raise exception 'FAILED: % (not refused)', label;
end $$;

insert into auth.users (id, email, email_confirmed_at)
select pg_temp.u(i), 'r253_' || i || '@t.io', now() from generate_series(1, 5) i;
insert into identity.users (id, email, display_name)
select pg_temp.u(i), 'r253_' || i || '@t.io', 'Move 253 ' || i
from generate_series(1, 5) i;

insert into gamification.h2h_months (month_start, is_pilot, seated_count, drawn_at)
values ('2027-01-01', false, 3, '2027-01-01 00:00Z');
-- Group 1, group 16 (index 6) and group 17 (index 7).
insert into gamification.h2h_leagues
  (id, month_start, division, group_index, capacity)
values (pg_temp.g(100), '2027-01-01', 1, 0, 20),
       (pg_temp.g(6), '2027-01-01', 2, 6, 20),
       (pg_temp.g(7), '2027-01-01', 2, 7, 20);
insert into gamification.h2h_league_members (league_id, month_start, user_id, slot)
values (pg_temp.g(100), '2027-01-01', pg_temp.u(1), 0),
       (pg_temp.g(7), '2027-01-01', pg_temp.u(2), 0),
       (pg_temp.g(6), '2027-01-01', pg_temp.u(3), 0);
insert into gamification.h2h_reserves (month_start, user_id, added_by)
values ('2027-01-01', pg_temp.u(4), pg_temp.u(5));

select pg_temp.refused($q$
  insert into gamification.h2h_seat_moves
    (id, month_start, from_round, kind, out_user, in_user,
     elite_league_id, elite_slot, extra_league_id, extra_slot)
  values (gen_random_uuid(), '2027-01-01', 2, 'absence',
          pg_temp.u(1), pg_temp.u(3), pg_temp.g(100), 0, pg_temp.g(6), 0)
$q$, 'h2h_seat_moves_neighbours', 'group 1 does not drop to group 16');

select pg_temp.refused($q$
  insert into gamification.h2h_reserve_moves
    (id, month_start, from_round, out_user, in_user, league_id, slot)
  values (gen_random_uuid(), '2027-01-01', 1,
          pg_temp.u(2), pg_temp.u(4), pg_temp.g(7), 0)
$q$, 'h2h_reserve_moves_upper_seat', 'group 17 takes no reserve');

select pg_temp.refused($q$
  insert into gamification.h2h_reserve_moves
    (id, month_start, from_round, out_user, in_user, league_id, slot,
     landing_league_id, landing_slot)
  values (gen_random_uuid(), '2027-01-01', 1,
          pg_temp.u(3), pg_temp.u(4), pg_temp.g(6), 0, pg_temp.g(6), 1)
$q$, 'h2h_reserve_moves_landing_seat', 'a relegated player does not land in 16');

insert into gamification.h2h_seat_moves
  (id, month_start, from_round, kind, out_user, in_user,
   elite_league_id, elite_slot, extra_league_id, extra_slot)
values (gen_random_uuid(), '2027-01-01', 2, 'absence',
        pg_temp.u(1), pg_temp.u(2), pg_temp.g(100), 0, pg_temp.g(7), 0);

insert into gamification.h2h_reserve_moves
  (id, month_start, from_round, out_user, in_user, league_id, slot,
   landing_league_id, landing_slot)
values (gen_random_uuid(), '2027-01-01', 1,
        pg_temp.u(3), pg_temp.u(4), pg_temp.g(6), 0, pg_temp.g(7), 1);

do $$
begin
  if gamification.h2h_seat_holder(pg_temp.g(100), 0::smallint)
       is distinct from pg_temp.u(2)
     or gamification.h2h_seat_holder(pg_temp.g(6), 0::smallint)
       is distinct from pg_temp.u(4)
     or gamification.h2h_seat_holder(pg_temp.g(7), 1::smallint)
       is distinct from pg_temp.u(3) then
    raise exception 'FAILED: the seats after the two moves';
  end if;
  raise notice 'ok - group 1 drops to 17, a reserve comes up into 16';
end $$;

rollback;
