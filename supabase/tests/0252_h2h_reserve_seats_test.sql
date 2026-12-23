-- Migration 0252: a reserve takes no seat. Rolled back at the end.
\set ON_ERROR_STOP on
begin;

create function pg_temp.u(n integer) returns uuid language sql immutable as $$
  select ('00000000-0252-4000-8252-0000000000' || lpad(n::text, 2, '0'))::uuid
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
select pg_temp.u(i), 'r252_' || i || '@t.io', now() from generate_series(1, 3) i;
insert into identity.users (id, email, display_name)
select pg_temp.u(i), 'r252_' || i || '@t.io', 'Reserve 252 ' || i
from generate_series(1, 3) i;

insert into gamification.h2h_months (month_start, is_pilot, seated_count, drawn_at)
values ('2027-01-01', false, 1, '2027-01-01 00:00Z');
insert into gamification.h2h_leagues
  (id, month_start, division, group_index, capacity)
values ('c2520000-0000-4000-8000-000000000001', '2027-01-01', 1, 0, 20);

insert into gamification.h2h_reserves (month_start, user_id, added_by)
values ('2027-01-01', pg_temp.u(1), pg_temp.u(3));

select pg_temp.refused($q$
  insert into gamification.h2h_league_members (league_id, month_start, user_id, slot)
  values ('c2520000-0000-4000-8000-000000000001', '2027-01-01', pg_temp.u(1), 0)
$q$, 'h2h_reserve_takes_no_seat', 'a reserve is not drawn');

select pg_temp.refused($q$
  insert into gamification.h2h_late_seats
    (id, month_start, league_id, slot, user_id, from_round, reason)
  values (gen_random_uuid(), '2027-01-01',
          'c2520000-0000-4000-8000-000000000001', 1, pg_temp.u(1), 2, 'newcomer')
$q$, 'h2h_reserve_takes_no_seat', 'a reserve is not a newcomer');

insert into gamification.h2h_league_members (league_id, month_start, user_id, slot)
values ('c2520000-0000-4000-8000-000000000001', '2027-01-01', pg_temp.u(2), 0);

select pg_temp.refused($q$
  insert into gamification.h2h_reserves (month_start, user_id, added_by)
  values ('2027-01-01', pg_temp.u(2), pg_temp.u(3))
$q$, 'h2h_reserves_unseated', 'a seated player is not a reserve');

rollback;
