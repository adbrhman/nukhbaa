-- ============================================================================
-- Migration 0250: the Elite Cup of January 2027 -- a bracket of 32 (NK446)
--
-- ADDITIVE ONLY. Checks are widened, one check and one function overload are
-- added and the stage trigger's function is replaced. No row of any table is
-- written, changed or removed.
--
--   h2h_cup_entries_group_range  group_number  1..9  -> 1..16
--   h2h_cup_stages_stage_known   stage gains round32 (January 2027 only,
--                                h2h_cup_stages_round32_month)
--   h2h_cup_pairs_slot_range     slot          1..8  -> 1..16
--
-- January 2027 plays round32, round16, quarter, semi, final on cup days
-- 1 to 5. December 2026 and every other month keep 0228's four days.
--
-- Apply in the SQL Editor after the owner's review, BEFORE pushing.
-- Safe to re-run.
-- ============================================================================

begin;

alter table gamification.h2h_cup_entries
  drop constraint if exists h2h_cup_entries_group_range;
alter table gamification.h2h_cup_entries
  add constraint h2h_cup_entries_group_range
  check (group_number between 1 and 16);

alter table gamification.h2h_cup_stages
  drop constraint if exists h2h_cup_stages_stage_known;
alter table gamification.h2h_cup_stages
  add constraint h2h_cup_stages_stage_known
  check (stage in ('round32', 'round16', 'quarter', 'semi', 'final'));

alter table gamification.h2h_cup_stages
  drop constraint if exists h2h_cup_stages_round32_month;
alter table gamification.h2h_cup_stages
  add constraint h2h_cup_stages_round32_month
  check (stage <> 'round32' or month_start = date '2027-01-01');

alter table gamification.h2h_cup_pairs
  drop constraint if exists h2h_cup_pairs_slot_range;
alter table gamification.h2h_cup_pairs
  add constraint h2h_cup_pairs_slot_range
  check (slot between 1 and 16);

-- The cup day of a bracket round in the month p_month.
create or replace function gamification.h2h_cup_bracket_day(
  p_stage text,
  p_month date
)
returns smallint
language sql
immutable
set search_path = ''
as $$
  select (case
            when p_month <> date '2027-01-01'
              then gamification.h2h_cup_bracket_day(p_stage)
            when p_stage = 'round32' then 1
            else gamification.h2h_cup_bracket_day(p_stage) + 1
          end)::smallint;
$$;

comment on function gamification.h2h_cup_bracket_day(text, date) is
  'The Elite Cup day of a bracket round (0250): January 2027 runs round32, '
  'round16, quarter, semi, final on days 1 to 5; other months keep 0228.';

create or replace function gamification.check_h2h_cup_stage()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_rounds   integer;
  v_last_day date;
  v_bracket  boolean;
  v_cup_day  smallint;
begin
  select count(*), max(r.day) into v_rounds, v_last_day
  from gamification.h2h_rounds r
  where r.month_start = new.month_start;
  if v_rounds < 19 then
    raise exception 'the league of % has % rounds, not 19',
      new.month_start, v_rounds
      using errcode = 'check_violation',
            constraint = 'h2h_cup_stages_after_league';
  end if;
  if new.day <= v_last_day then
    raise exception 'stage day % is not after the last round %',
      new.day, v_last_day
      using errcode = 'check_violation',
            constraint = 'h2h_cup_stages_after_league';
  end if;
  if exists (
    select 1 from gamification.h2h_cup_stages s
    where s.day = new.day and s.month_start <> new.month_start
  ) then
    raise exception 'day % holds another month''s cup', new.day
      using errcode = 'check_violation',
            constraint = 'h2h_cup_stages_day_taken';
  end if;
  -- A bracket month is one that holds (or is given) a round of thirty-two,
  -- a round of sixteen or a quarter-final.
  v_bracket := new.stage in ('round32', 'round16', 'quarter')
    or exists (
      select 1 from gamification.h2h_cup_stages s
      where s.month_start = new.month_start
        and s.stage in ('round32', 'round16', 'quarter')
    );
  v_cup_day := case when v_bracket
                    then gamification.h2h_cup_bracket_day(
                           new.stage, new.month_start)
                    else gamification.h2h_cup_day(new.place, new.stage)
               end;
  if exists (
    select 1 from gamification.h2h_cup_stages s
    where s.month_start = new.month_start
      and (s.day > new.day
           or (case when v_bracket
                    then gamification.h2h_cup_bracket_day(
                           s.stage, s.month_start)
                    else gamification.h2h_cup_day(s.place, s.stage)
               end) > v_cup_day
           or (s.day = new.day
               and (case when v_bracket
                         then gamification.h2h_cup_bracket_day(
                                s.stage, s.month_start)
                         else gamification.h2h_cup_day(s.place, s.stage)
                    end) <> v_cup_day))
  ) then
    raise exception 'stage day % is not after the cup''s last stage', new.day
      using errcode = 'check_violation',
            constraint = 'h2h_cup_stages_in_order';
  end if;
  return new;
end;
$$;

comment on table gamification.h2h_cup_stages is
  'One stage of the Elite Cup on one day (0190, 0212, 0228, 0250). The cup '
  'days come one after the other, after the month''s 19 rounds: January 2027 '
  'plays five bracket rounds, other bracket months four, older months three '
  'paths that share days 3 and 4. Append-only.';

insert into ops.applied_migrations (version)
values ('0250_round32_january_cup')
on conflict (version) do nothing;

commit;

-- Verification (read-only):
-- select version from ops.applied_migrations
--  where version = '0250_round32_january_cup';                       -- 1 row
-- select gamification.h2h_cup_bracket_day('final', date '2027-01-01'); -- 5
-- select gamification.h2h_cup_bracket_day('final', date '2026-12-01'); -- 4
