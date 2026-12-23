-- ============================================================================
-- Migration 0251: absence relegation from January 2027 (script 448)
--
-- ADDITIVE ONLY. Three new tables, their guards, a wider from_round range and
-- the replacement of guard and read functions and of the moves view. No row
-- is written, changed or removed. Months before January 2027 keep their rules.
--
--   * an absence swap may take effect from round 1 (until round 2 starts);
--   * groups 1 to 16 may go straight to group 17 or lower;
--   * h2h_reserves: three substitutes a month, holding no seat;
--   * h2h_reserve_moves: a reserve takes a seat of groups 1 to 16; the
--     relegated player takes a vacant seat of group 17 or lower, or none;
--   * h2h_owner_points: points the owner adds to a moved player, with why.
--
-- Apply BEFORE pushing. Safe to re-run.
-- ============================================================================

begin;

alter table gamification.h2h_seat_moves
  drop constraint if exists h2h_seat_moves_from_round_range;
alter table gamification.h2h_seat_moves
  add constraint h2h_seat_moves_from_round_range
    check (from_round between 1 and 19);

create table if not exists gamification.h2h_reserves (
  month_start date not null,
  user_id     uuid not null
    constraint h2h_reserves_user_fkey references identity.users (id),
  added_by    uuid not null
    constraint h2h_reserves_added_by_fkey references identity.users (id),
  created_at  timestamptz not null default clock_timestamp(),
  constraint h2h_reserves_pkey primary key (month_start, user_id),
  constraint h2h_reserves_january_on check (
    extract(day from month_start) = 1 and month_start >= date '2027-01-01')
);

create table if not exists gamification.h2h_reserve_moves (
  id          uuid primary key,
  month_start date     not null,
  from_round  smallint not null,
  out_user    uuid     not null
    constraint h2h_reserve_moves_out_fkey references identity.users (id),
  in_user     uuid     not null,
  league_id   uuid     not null
    constraint h2h_reserve_moves_league_fkey
      references gamification.h2h_leagues (id),
  slot        smallint not null,
  landing_league_id uuid
    constraint h2h_reserve_moves_landing_fkey
      references gamification.h2h_leagues (id),
  landing_slot      smallint,
  absent_rounds     jsonb not null default '[]'::jsonb,
  created_at  timestamptz not null default clock_timestamp(),
  constraint h2h_reserve_moves_reserve_fkey foreign key (month_start, in_user)
    references gamification.h2h_reserves (month_start, user_id),
  constraint h2h_reserve_moves_round_range check (from_round between 1 and 19),
  constraint h2h_reserve_moves_two_players check (out_user <> in_user),
  constraint h2h_reserve_moves_landing_pair
    check ((landing_league_id is null) = (landing_slot is null)),
  constraint h2h_reserve_moves_out_once unique (month_start, out_user),
  constraint h2h_reserve_moves_in_once unique (month_start, in_user),
  constraint h2h_reserve_moves_seat_round unique (league_id, slot, from_round),
  constraint h2h_reserve_moves_landing_round
    unique (landing_league_id, landing_slot, from_round)
);

create table if not exists gamification.h2h_owner_points (
  id          uuid primary key,
  month_start date     not null
    constraint h2h_owner_points_month_fkey
      references gamification.h2h_months (month_start),
  user_id     uuid     not null
    constraint h2h_owner_points_user_fkey references identity.users (id),
  points      smallint not null,
  reason      text     not null,
  added_by    uuid     not null
    constraint h2h_owner_points_added_by_fkey references identity.users (id),
  created_at  timestamptz not null default clock_timestamp(),
  constraint h2h_owner_points_nonzero check (points <> 0),
  constraint h2h_owner_points_reason_present
    check (length(btrim(reason)) > 0)
);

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
                and (v_elite.division = 1 or v_elite.group_index <= 11)
                and v_extra.division = 2 and v_extra.group_index >= 12)) then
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

create or replace function gamification.check_h2h_one_move()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_row   jsonb := to_jsonb(new);
  v_month date := (v_row->>'month_start')::date;
  v_round smallint := (v_row->>'from_round')::smallint;
  v_out   uuid := (v_row->>'out_user')::uuid;
  v_in    uuid := (v_row->>'in_user')::uuid;
begin
  if v_month < date '2026-12-01' then
    return new;
  end if;
  perform pg_advisory_xact_lock(
    hashtext('gamification.h2h_moves'),
    hashtext(v_month::text)
  );
  -- A swap the table's own keys refuse (out_once, in_once) is left to them.
  if tg_table_name = 'h2h_seat_moves' and exists (
    select 1 from gamification.h2h_seat_moves mv
     where mv.month_start = v_month
       and (mv.out_user = v_out or mv.in_user = v_in)
  ) then
    return new;
  end if;
  if exists (
    select 1 from (
      select mv.out_user as u, mv.from_round as r
        from gamification.h2h_seat_moves mv where mv.month_start = v_month
      union all
      select mv.in_user, mv.from_round
        from gamification.h2h_seat_moves mv where mv.month_start = v_month
      union all
      select v.out_user, v.from_round
        from gamification.h2h_seat_vacancies v where v.month_start = v_month
      union all
      select f.in_user, f.from_round
        from gamification.h2h_vacancy_fills f where f.month_start = v_month
      union all
      select rm.out_user, rm.from_round
        from gamification.h2h_reserve_moves rm where rm.month_start = v_month
      union all
      select rm.in_user, rm.from_round
        from gamification.h2h_reserve_moves rm where rm.month_start = v_month
    ) x
    where x.r = v_round and (x.u = v_out or x.u = v_in)
  ) then
    raise exception 'h2h move: a player moves once before round %', v_round
      using errcode = 'check_violation',
            constraint = 'h2h_one_move_per_round';
  end if;
  if v_out is not null and exists (
    select 1 from gamification.h2h_seat_moves mv
     where mv.month_start = v_month and mv.out_user = v_out
    union all
    select 1 from gamification.h2h_seat_vacancies v
     where v.month_start = v_month and v.out_user = v_out
    union all
    select 1 from gamification.h2h_reserve_moves rm
     where rm.month_start = v_month and rm.out_user = v_out
  ) then
    raise exception 'h2h move: % was relegated this month already', v_out
      using errcode = 'check_violation',
            constraint = 'h2h_one_relegation_a_month';
  end if;
  if v_in is not null and exists (
    select 1 from gamification.h2h_seat_moves mv
     where mv.month_start = v_month and mv.out_user = v_in
    union all
    select 1 from gamification.h2h_seat_vacancies v
     where v.month_start = v_month and v.out_user = v_in
    union all
    select 1 from gamification.h2h_reserve_moves rm
     where rm.month_start = v_month and rm.out_user = v_in
  ) then
    raise exception 'h2h move: % was relegated this month', v_in
      using errcode = 'check_violation',
            constraint = 'h2h_no_return_in_month';
  end if;
  return new;
end;
$$;

create or replace function gamification.h2h_seat_holder(
  p_league uuid,
  p_slot smallint
)
returns uuid
language sql
stable
set search_path = ''
as $$
  select x.user_id
    from (
      select m.user_id, 1 as from_round, m.joined_at as at
        from gamification.h2h_league_members m
       where m.league_id = p_league and m.slot = p_slot
         and not exists (
           select 1 from gamification.h2h_late_seats ls
            where ls.league_id = m.league_id
              and ls.user_id = m.user_id
              and ls.slot = m.slot
         )
      union all
      select w.user_id, 1, w.created_at
        from gamification.h2h_waiting_seats w
       where w.league_id = p_league and w.slot = p_slot
      union all
      select null::uuid, 1, f.created_at
        from gamification.h2h_vacancy_fills f
       where f.from_league_id = p_league and f.from_slot = p_slot
      union all
      select mv.in_user, mv.from_round, mv.created_at
        from gamification.h2h_seat_moves mv
       where mv.elite_league_id = p_league and mv.elite_slot = p_slot
      union all
      select mv.out_user, mv.from_round, mv.created_at
        from gamification.h2h_seat_moves mv
       where mv.extra_league_id = p_league and mv.extra_slot = p_slot
      union all
      select null::uuid, v.from_round, v.created_at
        from gamification.h2h_seat_vacancies v
       where v.league_id = p_league and v.slot = p_slot
      union all
      select f.in_user, f.from_round, f.created_at
        from gamification.h2h_vacancy_fills f
        join gamification.h2h_seat_vacancies v on v.id = f.vacancy_id
       where v.league_id = p_league and v.slot = p_slot
      union all
      select ls.user_id, ls.from_round, ls.created_at
        from gamification.h2h_late_seats ls
       where ls.league_id = p_league and ls.slot = p_slot
      union all
      select rm.in_user, rm.from_round, rm.created_at
        from gamification.h2h_reserve_moves rm
       where rm.league_id = p_league and rm.slot = p_slot
      union all
      select rm.out_user, rm.from_round, rm.created_at
        from gamification.h2h_reserve_moves rm
       where rm.landing_league_id = p_league and rm.landing_slot = p_slot
    ) x
   order by x.from_round desc, x.at desc
   limit 1;
$$;

create or replace view gamification.h2h_movements
with (security_invoker = true)
as
select m.month_start,
       m.user_id,
       'seat'::text                                         as kind,
       case when n.user_id is null then 'draw' else 'newcomer' end
                                                            as reason,
       null::uuid                                           as from_league_id,
       m.league_id                                          as to_league_id,
       null::smallint                                       as from_round,
       coalesce(n.seated_at, m.joined_at)                   as at
from gamification.h2h_league_members m
left join gamification.h2h_newcomer_seatings n
  on n.month_start = m.month_start and n.user_id = m.user_id
union all
select w.month_start, null::uuid, 'group_start', null, null, s.league_id,
       s.from_round, s.started_at
from gamification.h2h_group_starts s
join gamification.h2h_waiting_groups w on w.league_id = s.league_id
union all
select mv.month_start, mv.out_user, 'seat_move_down', mv.kind,
       mv.elite_league_id, mv.extra_league_id, mv.from_round, mv.created_at
from gamification.h2h_seat_moves mv
union all
select mv.month_start, mv.in_user, 'seat_move_up', mv.kind,
       mv.extra_league_id, mv.elite_league_id, mv.from_round, mv.created_at
from gamification.h2h_seat_moves mv
union all
select (e.payload->>'month')::date, e.user_id, 'month_end',
       coalesce(e.payload->>'reason', e.payload->>'outcome'),
       e.ref_id, null, null, e.occurred_at
from gamification.events e
where e.event_type = 'h2h_league_finished'
union all
select v.month_start, v.out_user, 'seat_vacated', v.kind,
       v.league_id, null, v.from_round, v.created_at
from gamification.h2h_seat_vacancies v
union all
select f.month_start, f.in_user, 'vacancy_filled', 'absence',
       f.from_league_id, v.league_id, f.from_round, f.created_at
from gamification.h2h_vacancy_fills f
join gamification.h2h_seat_vacancies v on v.id = f.vacancy_id
union all
select ws.month_start, ws.user_id, 'waiting_seat', ws.reason,
       null, ws.league_id, null, ws.created_at
from gamification.h2h_waiting_seats ws
union all
select ls.month_start, ls.user_id, 'late_seat', ls.reason,
       null, ls.league_id, ls.from_round, ls.created_at
from gamification.h2h_late_seats ls
union all
select rm.month_start, rm.out_user, 'reserve_move_down', 'absence',
       rm.league_id, rm.landing_league_id, rm.from_round, rm.created_at
from gamification.h2h_reserve_moves rm
union all
select rm.month_start, rm.in_user, 'reserve_move_up', 'absence',
       null, rm.league_id, rm.from_round, rm.created_at
from gamification.h2h_reserve_moves rm;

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
                and m.user_id = new.user_id) then
    raise exception 'h2h reserve: % has a seat', new.user_id
      using errcode = 'check_violation', constraint = 'h2h_reserves_unseated';
  end if;
  return new;
end;
$$;

-- A wrong email can be taken back until round 1 starts.
create or replace function gamification.check_h2h_reserve_removal()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if exists (
    select 1 from gamification.h2h_rounds r
      join gamification.h2h_round_locks k on k.round_id = r.id
     where r.month_start = old.month_start
  ) then
    raise exception 'h2h reserve: % has started', old.month_start
      using errcode = 'check_violation', constraint = 'h2h_reserves_frozen';
  end if;
  return old;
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
             or (v_from.division = 2 and v_from.group_index <= 11))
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
       or v_to.group_index < 12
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

create or replace function gamification.check_h2h_owner_points()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if not exists (
    select 1 from gamification.h2h_movements m
     where m.month_start = new.month_start and m.user_id = new.user_id
       and m.kind in ('seat_move_down', 'seat_move_up', 'reserve_move_down',
                      'reserve_move_up', 'seat_vacated', 'vacancy_filled')
  ) then
    raise exception 'h2h points: % did not move this month', new.user_id
      using errcode = 'check_violation',
            constraint = 'h2h_owner_points_moved_player';
  end if;
  return new;
end;
$$;

drop trigger if exists h2h_reserves_check on gamification.h2h_reserves;
create trigger h2h_reserves_check
  before insert on gamification.h2h_reserves
  for each row execute function gamification.check_h2h_reserve();
drop trigger if exists h2h_reserves_removal on gamification.h2h_reserves;
create trigger h2h_reserves_removal
  before delete on gamification.h2h_reserves
  for each row execute function gamification.check_h2h_reserve_removal();
drop trigger if exists h2h_reserves_reject_mutation on gamification.h2h_reserves;
create trigger h2h_reserves_reject_mutation
  before update on gamification.h2h_reserves
  for each row execute function gamification.reject_h2h_mutation();
drop trigger if exists h2h_reserve_moves_check on gamification.h2h_reserve_moves;
create trigger h2h_reserve_moves_check
  before insert on gamification.h2h_reserve_moves
  for each row execute function gamification.check_h2h_reserve_move();
drop trigger if exists h2h_reserve_moves_one_move on gamification.h2h_reserve_moves;
create trigger h2h_reserve_moves_one_move
  before insert on gamification.h2h_reserve_moves
  for each row execute function gamification.check_h2h_one_move();
drop trigger if exists h2h_reserve_moves_reject_mutation on gamification.h2h_reserve_moves;
create trigger h2h_reserve_moves_reject_mutation
  before update or delete on gamification.h2h_reserve_moves
  for each row execute function gamification.reject_h2h_mutation();
drop trigger if exists h2h_owner_points_check on gamification.h2h_owner_points;
create trigger h2h_owner_points_check
  before insert on gamification.h2h_owner_points
  for each row execute function gamification.check_h2h_owner_points();
drop trigger if exists h2h_owner_points_reject_mutation on gamification.h2h_owner_points;
create trigger h2h_owner_points_reject_mutation
  before update or delete on gamification.h2h_owner_points
  for each row execute function gamification.reject_h2h_mutation();

alter table gamification.h2h_admin_actions
  drop constraint if exists h2h_admin_actions_action_known;

alter table gamification.h2h_admin_actions
  add constraint h2h_admin_actions_action_known check (action in (
    'settings_saved', 'day_excluded', 'day_included', 'round_approved',
    'round_withdrawn', 'seat_added', 'jobs_run', 'pilot_started',
    'groups_added', 'seat_moved', 'round_excused',
    'reserve_added', 'reserve_removed', 'points_added'
  ));

alter table gamification.h2h_reserves enable row level security;
revoke all on gamification.h2h_reserves from anon, authenticated;
alter table gamification.h2h_reserve_moves enable row level security;
revoke all on gamification.h2h_reserve_moves from anon, authenticated;
alter table gamification.h2h_owner_points enable row level security;
revoke all on gamification.h2h_owner_points from anon, authenticated;
revoke all on gamification.h2h_movements from anon, authenticated;

insert into ops.applied_migrations (version)
values ('0251_h2h_january_absence')
on conflict (version) do nothing;

commit;
