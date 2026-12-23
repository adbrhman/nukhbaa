-- ============================================================================
-- Migration 0253: groups 1 to 16 from January 2027 (script 449a)
--
-- ADDITIVE ONLY. Replaces two guard functions of 0251, which counted four
-- elite groups. From January 2027 there are nine (division 1), so group 16
-- is division 2 index 6 and group 17 is index 7. No row is written, changed
-- or removed.
--
-- Apply BEFORE pushing. Safe to re-run.
-- ============================================================================

begin;

create or replace function gamification.check_h2h_seat_move()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_elite gamification.h2h_leagues%rowtype;
  v_extra gamification.h2h_leagues%rowtype;
begin
  if new.from_round = 1 and not (new.kind = 'absence'
     and new.month_start >= date '2027-01-01') then
    raise exception 'h2h seat move: round 1 is for absence, January 2027 on'
      using errcode = 'check_violation',
            constraint = 'h2h_seat_moves_first_round';
  end if;
  select * into v_elite from gamification.h2h_leagues
   where id = new.elite_league_id;
  select * into v_extra from gamification.h2h_leagues
   where id = new.extra_league_id;
  if v_elite.id is null or v_extra.id is null then
    return new;  -- the foreign keys report the missing group
  end if;
  if v_elite.month_start <> new.month_start
     or v_extra.month_start <> new.month_start then
    raise exception 'h2h seat move: both groups must belong to month %',
      new.month_start
      using errcode = 'check_violation',
            constraint = 'h2h_seat_moves_month_matches';
  end if;
  if new.month_start < date '2026-12-01' then
    if v_elite.division <> 1 or v_extra.division <> 2 then
      raise exception 'h2h seat move: an elite seat (1) for an extra seat (2)'
        using errcode = 'check_violation',
              constraint = 'h2h_seat_moves_divisions';
    end if;
  else
    if v_elite.division > v_extra.division then
      raise exception 'h2h seat move: a seat for a seat below it'
        using errcode = 'check_violation',
              constraint = 'h2h_seat_moves_divisions';
    end if;
    -- From January 2027 also from groups 1 to 16 (division 1, or division 2
    -- index 0 to 11) straight to group 17 or lower (index 12 on).
    if not ((v_elite.division = 1 and v_extra.division = 2
             and v_extra.group_index = 0)
            or (v_elite.division = 2 and v_extra.division = 2
                and v_extra.group_index = v_elite.group_index + 1)
            or (new.month_start >= date '2027-01-01'
                and (v_elite.division = 1 or v_elite.group_index <= 6)
                and v_extra.division = 2 and v_extra.group_index >= 7)) then
      raise exception 'h2h seat move: from a group to the one below it'
        using errcode = 'check_violation',
              constraint = 'h2h_seat_moves_neighbours';
    end if;
    if gamification.h2h_is_waiting(new.elite_league_id)
       or gamification.h2h_is_waiting(new.extra_league_id) then
      raise exception 'h2h seat move: a waiting group takes no swap'
        using errcode = 'check_violation',
              constraint = 'h2h_seat_moves_started';
    end if;
    -- A swap the table's own keys refuse (out_once, in_once) is left to
    -- them.
    if not exists (
         select 1 from gamification.h2h_seat_moves mv
          where mv.month_start = new.month_start
            and (mv.out_user = new.out_user or mv.in_user = new.in_user)
       )
       and (gamification.h2h_seat_holder(new.elite_league_id, new.elite_slot)
         is distinct from new.out_user
       or gamification.h2h_seat_holder(new.extra_league_id, new.extra_slot)
         is distinct from new.in_user) then
      raise exception 'h2h seat move: each player leaves the seat he holds'
        using errcode = 'check_violation',
              constraint = 'h2h_seat_moves_holders';
    end if;
  end if;
  if new.elite_slot < 0 or new.elite_slot >= v_elite.capacity
     or new.extra_slot < 0 or new.extra_slot >= v_extra.capacity then
    raise exception 'h2h seat move: a slot outside its group'
      using errcode = 'check_violation',
            constraint = 'h2h_seat_moves_slot_in_capacity';
  end if;
  if exists (
    select 1 from gamification.h2h_seat_moves m
     where m.month_start = new.month_start
       and m.out_user = new.in_user
  ) then
    raise exception 'h2h seat move: a relegated player does not come back '
      'in the same month'
      using errcode = 'check_violation',
            constraint = 'h2h_seat_moves_no_return';
  end if;
  if exists (
    select 1
      from gamification.h2h_rounds r
      join gamification.h2h_round_locks k on k.round_id = r.id
     where r.month_start = new.month_start
       -- A round 1 absence is known only after round 1: that swap is
       -- back-dated, and allowed until round 2 starts.
       and r.round_no = case
             when new.from_round = 1 and new.kind = 'absence'
                  and new.month_start >= date '2027-01-01' then 2
             else new.from_round
           end
  ) then
    raise exception 'h2h seat move: round % already started', new.from_round
      using errcode = 'check_violation',
            constraint = 'h2h_seat_moves_round_not_started';
  end if;
  return new;
end;
$$;

create or replace function gamification.check_h2h_reserve_move()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_from gamification.h2h_leagues%rowtype;
  v_to   gamification.h2h_leagues%rowtype;
begin
  select * into v_from from gamification.h2h_leagues where id = new.league_id;
  if v_from.id is null then
    return new;  -- the foreign key reports the missing group
  end if;
  if v_from.month_start <> new.month_start
     or not (v_from.division = 1
             or (v_from.division = 2 and v_from.group_index <= 6))
     or new.slot < 0 or new.slot >= v_from.capacity then
    raise exception 'h2h reserve move: a seat of groups 1 to 16 of the month'
      using errcode = 'check_violation',
            constraint = 'h2h_reserve_moves_upper_seat';
  end if;
  if gamification.h2h_seat_holder(new.league_id, new.slot)
     is distinct from new.out_user then
    raise exception 'h2h reserve move: % does not hold that seat', new.out_user
      using errcode = 'check_violation',
            constraint = 'h2h_reserve_moves_holder';
  end if;
  if new.landing_league_id is not null then
    select * into v_to from gamification.h2h_leagues
     where id = new.landing_league_id;
    if v_to.id is null then
      return new;
    end if;
    if v_to.month_start <> new.month_start or v_to.division <> 2
       or v_to.group_index < 7
       or new.landing_slot < 0 or new.landing_slot >= v_to.capacity
       or gamification.h2h_is_waiting(v_to.id)
       or gamification.h2h_seat_holder(v_to.id, new.landing_slot) is not null
    then
      raise exception 'h2h reserve move: a vacant seat of group 17 or lower'
        using errcode = 'check_violation',
              constraint = 'h2h_reserve_moves_landing_seat';
    end if;
  end if;
  if exists (
    select 1 from gamification.h2h_rounds r
      join gamification.h2h_round_locks k on k.round_id = r.id
     where r.month_start = new.month_start
       and r.round_no = case when new.from_round = 1 then 2
                             else new.from_round end
  ) then
    raise exception 'h2h reserve move: too late for round %', new.from_round
      using errcode = 'check_violation',
            constraint = 'h2h_reserve_moves_round_not_started';
  end if;
  return new;
end;
$$;

insert into ops.applied_migrations (version)
values ('0253_h2h_january_groups')
on conflict (version) do nothing;

commit;
