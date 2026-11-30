-- ============================================================================
-- Migration 0229: a late seat in a group that plays (script 388)
--
-- ADDITIVE ONLY. One new append-only table, its guard, and the replacement
-- of one read function (h2h_seat_holder) and of the moves view, each with
-- what it read before plus the new table. No row of any existing table is
-- written, changed or removed.
--
-- Why: decided by the owner on 2026-11-30, from December 2026 on:
--   * a new player joins at his first real prediction a group that plays,
--     from the first round that has not started: the oldest seat an absent
--     player left, else an empty seat of the last group, else a new group
--     that plays at once. No waiting group;
--   * a player of the last group who left his seat for absence comes back
--     the same way at his first real prediction after he left, to another
--     group than any he held a seat in this month (a group never reads one
--     player twice);
--   * the seat is read from its round (h2h_late_seats.from_round), so no
--     round before it counts as an absence.
-- A seat never used before is also written to h2h_league_members (0100),
-- as a new player's seat always was; h2h_late_seats then says from which
-- round it is held. November 2026 and every earlier month are untouched:
-- the guard refuses a late seat before December 2026.
--
-- Apply BEFORE pushing the server. Safe to re-run.
-- ============================================================================

begin;

create table if not exists gamification.h2h_late_seats (
  id          uuid primary key,
  month_start date     not null
    constraint h2h_late_seats_month_fkey
      references gamification.h2h_months (month_start),
  league_id   uuid     not null
    constraint h2h_late_seats_league_fkey
      references gamification.h2h_leagues (id),
  slot        smallint not null,
  user_id     uuid     not null
    constraint h2h_late_seats_user_fkey
      references identity.users (id),
  from_round  smallint not null,
  reason      text     not null,
  created_at  timestamptz not null default clock_timestamp(),
  constraint h2h_late_seats_reason_known
    check (reason in ('newcomer', 'return')),
  constraint h2h_late_seats_from_round_range
    check (from_round between 1 and 19),
  constraint h2h_late_seats_seat_round_uniq
    unique (league_id, slot, from_round),
  constraint h2h_late_seats_user_reason_uniq
    unique (month_start, user_id, reason)
);

comment on table gamification.h2h_late_seats is
  'A seat taken after the draw in a group that plays (0229, December 2026 '
  'on): by a new player at his first prediction, or by a player back from '
  'absence, held from from_round. Append-only, server-only.';

-- Who holds seat [p_slot] of group [p_league] now (0214), and a late seat:
-- a member row that has a late seat is read from the late seat's round.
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
    ) x
   order by x.from_round desc, x.at desc
   limit 1;
$$;

comment on function gamification.h2h_seat_holder(uuid, smallint) is
  'The holder of one seat now (0214, 0229), null when vacant.';

create or replace function gamification.check_h2h_late_seat()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_league gamification.h2h_leagues%rowtype;
begin
  perform pg_advisory_xact_lock(
    hashtext('gamification.h2h_late_seats'),
    hashtext(new.league_id::text)
  );
  select * into v_league from gamification.h2h_leagues
   where id = new.league_id;
  if v_league.id is null then
    return new;  -- the foreign key reports the missing group
  end if;
  if v_league.month_start <> new.month_start then
    raise exception 'h2h late seat: month % differs from the group''s %',
      new.month_start, v_league.month_start
      using errcode = 'check_violation',
            constraint = 'h2h_late_seats_month_matches';
  end if;
  if new.month_start < date '2026-12-01' then
    raise exception 'h2h late seat: none before December 2026 (%)',
      new.month_start
      using errcode = 'check_violation',
            constraint = 'h2h_late_seats_december_on';
  end if;
  if exists (
    select 1 from gamification.h2h_waiting_groups w
     where w.league_id = new.league_id
  ) then
    raise exception 'h2h late seat: % is a waiting group', new.league_id
      using errcode = 'check_violation',
            constraint = 'h2h_late_seats_playing_only';
  end if;
  if new.slot < 0 or new.slot >= v_league.capacity then
    raise exception 'h2h late seat: a slot outside its group'
      using errcode = 'check_violation',
            constraint = 'h2h_late_seats_slot_in_capacity';
  end if;
  if exists (
       select 1 from gamification.h2h_league_members m
        where m.league_id = new.league_id and m.user_id = new.user_id
     )
     or exists (
       select 1 from gamification.h2h_late_seats ls
        where ls.league_id = new.league_id and ls.user_id = new.user_id
     )
     or exists (
       select 1 from gamification.h2h_seat_moves mv
        where new.league_id in (mv.elite_league_id, mv.extra_league_id)
          and new.user_id in (mv.in_user, mv.out_user)
     )
     or exists (
       select 1 from gamification.h2h_waiting_seats ws
        where ws.league_id = new.league_id and ws.user_id = new.user_id
     )
     or exists (
       select 1
         from gamification.h2h_vacancy_fills f
         join gamification.h2h_seat_vacancies v on v.id = f.vacancy_id
        where v.league_id = new.league_id and f.in_user = new.user_id
     ) then
    raise exception 'h2h late seat: % held a seat of % this month',
      new.user_id, new.league_id
      using errcode = 'check_violation',
            constraint = 'h2h_late_seats_new_group';
  end if;
  if gamification.h2h_seat_holder(new.league_id, new.slot) is not null then
    raise exception 'h2h late seat % of % is held', new.slot, new.league_id
      using errcode = 'check_violation',
            constraint = 'h2h_late_seats_seat_free';
  end if;
  if exists (
    select 1
      from gamification.h2h_rounds r
      join gamification.h2h_round_locks k on k.round_id = r.id
     where r.month_start = new.month_start
       and r.round_no >= new.from_round
  ) then
    raise exception 'h2h late seat: round % already started', new.from_round
      using errcode = 'check_violation',
            constraint = 'h2h_late_seats_round_not_started';
  end if;
  if new.reason = 'newcomer' and (
       exists (
         select 1 from gamification.h2h_league_members m
          where m.month_start = new.month_start and m.user_id = new.user_id
       )
       or exists (
         select 1 from gamification.h2h_waiting_seats ws
          where ws.month_start = new.month_start and ws.user_id = new.user_id
       )
       or exists (
         select 1 from gamification.h2h_vacancy_fills f
          where f.month_start = new.month_start and f.in_user = new.user_id
       )
     ) then
    raise exception 'h2h late seat: % has a seat this month', new.user_id
      using errcode = 'check_violation',
            constraint = 'h2h_late_seats_newcomer_unseated';
  end if;
  if new.reason = 'return' and not exists (
       select 1 from gamification.h2h_seat_vacancies v
        where v.month_start = new.month_start and v.out_user = new.user_id
     ) then
    raise exception 'h2h late seat: % left no seat for absence this month',
      new.user_id
      using errcode = 'check_violation',
            constraint = 'h2h_late_seats_return_after_vacancy';
  end if;
  return new;
end;
$$;

drop trigger if exists h2h_late_seats_check on gamification.h2h_late_seats;
create trigger h2h_late_seats_check
  before insert on gamification.h2h_late_seats
  for each row
  execute function gamification.check_h2h_late_seat();

drop trigger if exists h2h_late_seats_reject_mutation
  on gamification.h2h_late_seats;
create trigger h2h_late_seats_reject_mutation
  before update or delete on gamification.h2h_late_seats
  for each row execute function gamification.reject_h2h_mutation();

-- ---------------------------------------------------------------------------
-- Every move of a player, with its reason (0214's view and the late seat)
-- ---------------------------------------------------------------------------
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
from gamification.h2h_late_seats ls;

comment on view gamification.h2h_movements is
  'Every move of a head-to-head player with its reason (0213, 0214, 0229): '
  'the draw, a new player, a group start, a seat swap, a seat vacated for '
  'absence, a vacant seat filled, a waiting seat taken again, a late seat '
  'in a group that plays, the month''s end. Read-only, server-only; read '
  'by supabase/queries/h2h_movements.sql.';

alter table gamification.h2h_late_seats enable row level security;
revoke all on gamification.h2h_late_seats from anon, authenticated;
revoke all on gamification.h2h_movements from anon, authenticated;

insert into ops.applied_migrations (version)
values ('0229_h2h_late_seats')
on conflict (version) do nothing;

commit;

-- Verification (read-only):
-- select version from ops.applied_migrations
--  where version = '0229_h2h_late_seats';                          -- 1 row
-- select relrowsecurity from pg_class
--  where oid = 'gamification.h2h_late_seats'::regclass;            -- true
