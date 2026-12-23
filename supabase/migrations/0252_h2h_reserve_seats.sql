-- ============================================================================
-- Migration 0252: a reserve is never seated (script 448b)
--
-- ADDITIVE ONLY. One guard function, three triggers, and a wider check of
-- who may become a reserve. No row is written, changed or removed.
--
-- Apply BEFORE pushing. Safe to re-run.
-- ============================================================================

begin;

create or replace function gamification.check_h2h_reserve_unseated()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  perform pg_advisory_xact_lock(
    hashtext('gamification.h2h_moves'), hashtext(new.month_start::text));
  if exists (select 1 from gamification.h2h_reserves r
              where r.month_start = new.month_start
                and r.user_id = new.user_id) then
    raise exception 'h2h reserve: % takes no seat outside a call-up',
      new.user_id
      using errcode = 'check_violation',
            constraint = 'h2h_reserve_takes_no_seat';
  end if;
  return new;
end;
$$;

-- "a_": fires before the table's other guards.
drop trigger if exists a_h2h_reserve_unseated on gamification.h2h_league_members;
create trigger a_h2h_reserve_unseated
  before insert on gamification.h2h_league_members
  for each row execute function gamification.check_h2h_reserve_unseated();
drop trigger if exists a_h2h_reserve_unseated on gamification.h2h_late_seats;
create trigger a_h2h_reserve_unseated
  before insert on gamification.h2h_late_seats
  for each row execute function gamification.check_h2h_reserve_unseated();
drop trigger if exists a_h2h_reserve_unseated on gamification.h2h_waiting_seats;
create trigger a_h2h_reserve_unseated
  before insert on gamification.h2h_waiting_seats
  for each row execute function gamification.check_h2h_reserve_unseated();

create or replace function gamification.check_h2h_reserve()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  perform pg_advisory_xact_lock(
    hashtext('gamification.h2h_moves'), hashtext(new.month_start::text));
  if (select count(*) from gamification.h2h_reserves r
       where r.month_start = new.month_start
         and r.user_id <> new.user_id) >= 3 then
    raise exception 'h2h reserve: % already has three', new.month_start
      using errcode = 'check_violation', constraint = 'h2h_reserves_three';
  end if;
  if exists (select 1 from gamification.h2h_league_members m
              where m.month_start = new.month_start
                and m.user_id = new.user_id)
     or exists (select 1 from gamification.h2h_late_seats ls
                 where ls.month_start = new.month_start
                   and ls.user_id = new.user_id)
     or exists (select 1 from gamification.h2h_waiting_seats ws
                 where ws.month_start = new.month_start
                   and ws.user_id = new.user_id) then
    raise exception 'h2h reserve: % has a seat', new.user_id
      using errcode = 'check_violation', constraint = 'h2h_reserves_unseated';
  end if;
  return new;
end;
$$;

insert into ops.applied_migrations (version)
values ('0252_h2h_reserve_seats')
on conflict (version) do nothing;

commit;
