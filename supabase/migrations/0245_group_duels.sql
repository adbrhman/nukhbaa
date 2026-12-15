-- ============================================================================
-- Migration 0245: the daily duels of a duels group (sqd08b,
-- docs/handoff/two-leg-duels-plan.md, section 6b, owner decisions 2026-12-15)
--
-- ADDITIVE ONLY. Four new tables in the "group" schema and the guards that
-- go with them. No existing table, row or function is changed or removed, and
-- nothing reads or writes the new tables yet: the application, the server and
-- the app come after it (sqd08c onwards).
--
-- What it keeps. A group whose system is 'duels' (0243) plays one duel per
-- member per day: a new opponent each day until everyone has met everyone,
-- then a new cycle starts (the circle method, GroupDuelPairingPolicy). The
-- member with more points that day wins, level points are a draw
-- (GroupDuelOutcomePolicy). A day on which no match was settled is cancelled
-- and counts for nobody. The league points (3 win, 1 draw, 0 loss) are not
-- stored: a ranking counts the results.
--
-- 1. "group".group_duel_cycles   one cycle of one group: the members who take
--                                part are frozen when it begins.
-- 2. "group".group_duel_members  the frozen roster of a cycle. Someone who joins
--                                the group later takes part from the next cycle.
-- 3. "group".group_duel_days     one decided Riyadh day of a cycle: settled
--                                (with its number in the cycle, and the member
--                                who rests when the roster is odd) or cancelled.
-- 4. "group".group_duel_pairs    who met whom on a settled day, with the points
--                                of each and the result.
--
-- A day is written once it is decided, so a row here is final: the pairs of a
-- day that is still being played are worked out from the roster by the
-- application and are not stored.
--
-- A cancelled day takes no number: the days of a cycle are numbered 0, 1, 2
-- in the order they were settled (the day index the pairing policy takes), so
-- a cancelled day never makes two members skip their meeting. This is a
-- choice of mine for the owner to confirm before sqd08c, not one of the
-- owner's decisions.
--
-- What the database guarantees:
--   * a cycle belongs to a group whose system is 'duels'; cycles are numbered
--     1, 2, 3 in order; a cycle begins only after the one before it is
--     complete and after the last day written, and never in the future;
--   * the roster of a cycle holds members of its group when it is written, a
--     member once, and it is frozen as soon as the cycle has a day;
--   * a day is written for the current cycle of its group, with at least 6
--     members in the roster, not before the cycle began, not in the future,
--     later than every day written before it, and once per group and Riyadh
--     day; a settled day carries the next number of its cycle (which never
--     reaches the cycle's length: n - 1 days for an even roster, n for an
--     odd one) and a resting member exactly when the roster is odd; a
--     cancelled day carries neither;
--   * pairs belong to a settled day, are written in the transaction that
--     writes the day, and join two different members of the roster; a member
--     is in one pair per day and never in a pair on the day he rests; two
--     members meet once per cycle; the result agrees with the points;
--   * nothing here is changed after it is written, and rows leave only with
--     their group (the cycles, the days and the pairs with it).
-- What it does NOT guarantee, on purpose: that a day holds every pair the
-- circle method gives (the application writes the day and all its pairs in
-- one transaction, and does not pass closed_at), that the points are the
-- real match points of that day, that a day is written only when its matches
-- are settled, and who counts as present: a member who leaves the group keeps
-- his place in the roster until the cycle ends, as a player keeps his seat in
-- a friend duel room (0235).
--
-- Server-only, like 0235 and 0244: RLS on, nothing granted to anon or
-- authenticated. Apply AFTER 0244 and BEFORE deploying the server that will
-- write these tables. Safe to re-run.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- The cycles
-- ---------------------------------------------------------------------------
create table if not exists "group".group_duel_cycles (
  id         uuid        primary key,
  -- Deleting a group takes its cycles, rosters, days and pairs with it.
  group_id   uuid        not null
    constraint group_duel_cycles_group_id_fkey
      references "group".groups (id) on delete cascade,
  -- 1-based, in the order the cycles were made.
  cycle_no   integer     not null,
  -- The first Riyadh day of the cycle, as a date.
  starts_on  date        not null,
  created_at timestamptz not null default now(),
  constraint group_duel_cycles_no_chk check (cycle_no >= 1),
  constraint group_duel_cycles_group_no_uniq unique (group_id, cycle_no),
  constraint group_duel_cycles_group_start_uniq unique (group_id, starts_on),
  -- Lets the days point at a cycle of a given group.
  constraint group_duel_cycles_group_id_id_uniq unique (group_id, id)
);

comment on table "group".group_duel_cycles is
  'A cycle of a duels group (0245): everyone meets everyone once, then the '
  'next cycle begins with the members of that day. Server-only.';
comment on column "group".group_duel_cycles.starts_on is
  'The first Riyadh day of the cycle, as a date.';

-- ---------------------------------------------------------------------------
-- The roster of a cycle
-- ---------------------------------------------------------------------------
create table if not exists "group".group_duel_members (
  cycle_id   uuid        not null
    constraint group_duel_members_cycle_id_fkey
      references "group".group_duel_cycles (id) on delete cascade,
  user_id    uuid        not null
    constraint group_duel_members_user_id_fkey
      references identity.users (id) on delete restrict,
  created_at timestamptz not null default now(),
  constraint group_duel_members_pkey primary key (cycle_id, user_id)
);

comment on table "group".group_duel_members is
  'The members who take part in a cycle (0245), frozen when its first day is '
  'written. Server-only.';

-- ---------------------------------------------------------------------------
-- The days
-- ---------------------------------------------------------------------------
create table if not exists "group".group_duel_days (
  id              uuid        primary key,
  group_id        uuid        not null,
  cycle_id        uuid        not null,
  -- The Riyadh calendar day, as a date.
  day             date        not null,
  status          text        not null,
  -- 0-based number among the settled days of the cycle; null when cancelled.
  day_no          smallint,
  -- The member with no opponent (an odd roster); null otherwise.
  resting_user_id uuid,
  closed_at       timestamptz not null default now(),
  constraint group_duel_days_cycle_fkey
    foreign key (group_id, cycle_id)
    references "group".group_duel_cycles (group_id, id)
    on delete cascade,
  constraint group_duel_days_resting_fkey
    foreign key (cycle_id, resting_user_id)
    references "group".group_duel_members (cycle_id, user_id)
    on delete cascade,
  constraint group_duel_days_status_chk
    check (status in ('settled', 'cancelled')),
  constraint group_duel_days_day_no_chk
    check ((status = 'settled') = (day_no is not null)
           and coalesce(day_no >= 0, true)),
  constraint group_duel_days_resting_chk
    check (resting_user_id is null or status = 'settled'),
  constraint group_duel_days_group_day_uniq unique (group_id, day),
  constraint group_duel_days_cycle_no_uniq unique (cycle_id, day_no),
  -- Lets the pairs point at a day of a given cycle.
  constraint group_duel_days_id_cycle_uniq unique (id, cycle_id)
);

comment on table "group".group_duel_days is
  'A decided day of a cycle of a duels group (0245): settled, or cancelled '
  'because no match was settled that day. Written once, never changed. '
  'Server-only.';
comment on column "group".group_duel_days.day_no is
  '0-based number among the settled days of the cycle (the day index of '
  'GroupDuelPairingPolicy); null for a cancelled day, which takes no number.';
comment on column "group".group_duel_days.closed_at is
  'When the day was written. The pairs of the day must be written in the '
  'same transaction, so the application leaves this to its default.';

-- ---------------------------------------------------------------------------
-- The pairs of a settled day
-- ---------------------------------------------------------------------------
create table if not exists "group".group_duel_pairs (
  day_id         uuid        not null,
  -- The cycle of the day, kept here so both members are checked against its
  -- roster by foreign keys.
  cycle_id       uuid        not null,
  first_user_id  uuid        not null,
  second_user_id uuid        not null,
  -- The points of each member that day, written once by the server.
  first_points   integer     not null,
  second_points  integer     not null,
  result         text        not null,
  constraint group_duel_pairs_pkey primary key (day_id, first_user_id),
  constraint group_duel_pairs_second_once_uniq unique (day_id, second_user_id),
  constraint group_duel_pairs_day_fkey
    foreign key (day_id, cycle_id)
    references "group".group_duel_days (id, cycle_id)
    on delete cascade,
  constraint group_duel_pairs_first_fkey
    foreign key (cycle_id, first_user_id)
    references "group".group_duel_members (cycle_id, user_id)
    on delete cascade,
  constraint group_duel_pairs_second_fkey
    foreign key (cycle_id, second_user_id)
    references "group".group_duel_members (cycle_id, user_id)
    on delete cascade,
  constraint group_duel_pairs_distinct_chk
    check (second_user_id <> first_user_id),
  constraint group_duel_pairs_points_chk
    check (first_points >= 0 and second_points >= 0),
  constraint group_duel_pairs_result_chk
    check ((result = 'first_wins' and first_points > second_points)
           or (result = 'second_wins' and first_points < second_points)
           or (result = 'draw' and first_points = second_points))
);

-- Two members meet once per cycle, whichever of them is listed first.
create unique index if not exists group_duel_pairs_cycle_meeting_uniq
  on "group".group_duel_pairs (
    cycle_id,
    least(first_user_id, second_user_id),
    greatest(first_user_id, second_user_id)
  );

comment on table "group".group_duel_pairs is
  'Who met whom on a settled day of a duels group (0245), with the points of '
  'each and the result: first_wins, second_wins or draw. Written once with '
  'its day, never changed. Server-only.';

-- ---------------------------------------------------------------------------
-- Guards: the cycles
-- ---------------------------------------------------------------------------

-- A cycle is made for a duels group, in order, after the one before it is
-- complete and after the last day written, and not in the future. The group
-- row is locked while it is checked.
create or replace function "group".check_group_duel_cycle_insert()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_system  text;
  v_last    integer;
  v_prev    uuid;
  v_members integer;
  v_len     integer;
  v_done    integer;
begin
  select g.system
    into v_system
    from "group".groups g
   where g.id = new.group_id
     for update;
  if not found then
    return new;  -- the foreign key reports the missing group
  end if;
  if v_system <> 'duels' then
    raise exception 'group % does not play duels', new.group_id
      using errcode = 'check_violation',
            constraint = 'group_duel_cycles_duels_system';
  end if;

  select coalesce(max(c.cycle_no), 0)
    into v_last
    from "group".group_duel_cycles c
   where c.group_id = new.group_id;
  if new.cycle_no <> v_last + 1 then
    raise exception 'the cycles of group % follow each other', new.group_id
      using errcode = 'check_violation',
            constraint = 'group_duel_cycles_in_order';
  end if;

  -- The cycle before is complete: every member has met every other, that is
  -- n - 1 settled days for an even roster and n for an odd one.
  if v_last > 0 then
    select c.id
      into v_prev
      from "group".group_duel_cycles c
     where c.group_id = new.group_id
       and c.cycle_no = v_last;
    select count(*)
      into v_members
      from "group".group_duel_members m
     where m.cycle_id = v_prev;
    v_len := v_members - 1 + (v_members % 2);
    select count(*)
      into v_done
      from "group".group_duel_days d
     where d.cycle_id = v_prev
       and d.status = 'settled';
    if v_members < 6 or v_done < v_len then
      raise exception 'cycle % of group % is not complete', v_last,
        new.group_id
        using errcode = 'check_violation',
              constraint = 'group_duel_cycles_previous_complete';
    end if;
  end if;

  if exists (
    select 1
      from "group".group_duel_days d
     where d.group_id = new.group_id
       and d.day >= new.starts_on
  ) then
    raise exception 'a cycle of group % begins after its last day', new.group_id
      using errcode = 'check_violation',
            constraint = 'group_duel_cycles_after_last_day';
  end if;

  if new.starts_on > (now() at time zone 'Asia/Riyadh')::date then
    raise exception 'a cycle of group % does not begin in the future',
      new.group_id
      using errcode = 'check_violation',
            constraint = 'group_duel_cycles_not_future';
  end if;
  return new;
end;
$$;

drop trigger if exists group_duel_cycles_check_insert
  on "group".group_duel_cycles;
create trigger group_duel_cycles_check_insert
  before insert on "group".group_duel_cycles
  for each row
  execute function "group".check_group_duel_cycle_insert();

-- ---------------------------------------------------------------------------
-- Guards: the roster
-- ---------------------------------------------------------------------------

-- A member of the roster is a member of the group when he is written, and the
-- roster is frozen as soon as the cycle has a day. The cycle row is locked
-- while it is checked, so a day cannot slip in between.
create or replace function "group".check_group_duel_member_insert()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_group uuid;
begin
  select c.group_id
    into v_group
    from "group".group_duel_cycles c
   where c.id = new.cycle_id
     for update;
  if not found then
    return new;  -- the foreign key reports the missing cycle
  end if;

  if not exists (
    select 1
      from "group".group_memberships m
     where m.group_id = v_group
       and m.user_id = new.user_id
  ) then
    raise exception 'user % is not a member of the group of cycle %',
      new.user_id, new.cycle_id
      using errcode = 'check_violation',
            constraint = 'group_duel_members_of_group';
  end if;

  if exists (
    select 1
      from "group".group_duel_days d
     where d.cycle_id = new.cycle_id
  ) then
    raise exception 'the roster of cycle % is frozen', new.cycle_id
      using errcode = 'check_violation',
            constraint = 'group_duel_members_roster_frozen';
  end if;
  return new;
end;
$$;

drop trigger if exists group_duel_members_check_insert
  on "group".group_duel_members;
create trigger group_duel_members_check_insert
  before insert on "group".group_duel_members
  for each row
  execute function "group".check_group_duel_member_insert();

-- ---------------------------------------------------------------------------
-- Guards: the days
-- ---------------------------------------------------------------------------

-- A day is written for the current cycle of its group. The cycle row is
-- locked while the day is checked, which also serialises the days of a cycle.
create or replace function "group".check_group_duel_day_insert()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_no      integer;
  v_start   date;
  v_members integer;
  v_len     integer;
  v_done    integer;
begin
  select c.cycle_no, c.starts_on
    into v_no, v_start
    from "group".group_duel_cycles c
   where c.id = new.cycle_id
     and c.group_id = new.group_id
     for update;
  if not found then
    return new;  -- the foreign key reports the missing cycle
  end if;

  if exists (
    select 1
      from "group".group_duel_cycles c
     where c.group_id = new.group_id
       and c.cycle_no > v_no
  ) then
    raise exception 'cycle % of group % is over: days go to the current cycle',
      v_no, new.group_id
      using errcode = 'check_violation',
            constraint = 'group_duel_days_current_cycle';
  end if;

  if new.day < v_start then
    raise exception 'a day of cycle % is not before the cycle begins',
      new.cycle_id
      using errcode = 'check_violation',
            constraint = 'group_duel_days_after_cycle_start';
  end if;

  if new.day > (now() at time zone 'Asia/Riyadh')::date then
    raise exception 'a day of group % is decided when it has come',
      new.group_id
      using errcode = 'check_violation',
            constraint = 'group_duel_days_not_future';
  end if;

  -- The days go in order. The same day twice is left to the unique
  -- constraint on (group_id, day).
  if exists (
    select 1
      from "group".group_duel_days d
     where d.group_id = new.group_id
       and d.day > new.day
  ) then
    raise exception 'the days of group % go in order', new.group_id
      using errcode = 'check_violation',
            constraint = 'group_duel_days_in_order';
  end if;

  select count(*)
    into v_members
    from "group".group_duel_members m
   where m.cycle_id = new.cycle_id;
  if v_members < 6 then
    raise exception 'cycle % has % members: a duels group needs 6',
      new.cycle_id, v_members
      using errcode = 'check_violation',
            constraint = 'group_duel_days_min_members';
  end if;

  -- n - 1 settled days for an even roster, n for an odd one.
  v_len := v_members - 1 + (v_members % 2);
  select count(*)
    into v_done
    from "group".group_duel_days d
   where d.cycle_id = new.cycle_id
     and d.status = 'settled';
  if v_done >= v_len then
    raise exception 'cycle % is complete: the next day is in the next cycle',
      new.cycle_id
      using errcode = 'check_violation',
            constraint = 'group_duel_days_cycle_full';
  end if;

  if new.status = 'settled' then
    if new.day_no is distinct from v_done then
      raise exception 'the next settled day of cycle % is number %',
        new.cycle_id, v_done
        using errcode = 'check_violation',
              constraint = 'group_duel_days_in_sequence';
    end if;
    if v_members % 2 = 1 and new.resting_user_id is null then
      raise exception 'cycle % has an odd roster: one member rests each day',
        new.cycle_id
        using errcode = 'check_violation',
              constraint = 'group_duel_days_rest_required';
    end if;
    if v_members % 2 = 0 and new.resting_user_id is not null then
      raise exception 'cycle % has an even roster: nobody rests', new.cycle_id
        using errcode = 'check_violation',
              constraint = 'group_duel_days_rest_odd_only';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists group_duel_days_check_insert
  on "group".group_duel_days;
create trigger group_duel_days_check_insert
  before insert on "group".group_duel_days
  for each row
  execute function "group".check_group_duel_day_insert();

-- ---------------------------------------------------------------------------
-- Guards: the pairs
-- ---------------------------------------------------------------------------

-- A pair belongs to a settled day written in this same transaction (now() is
-- the start of the transaction, and so is the default of closed_at). A member
-- is in one pair per day and not in a pair on the day he rests.
create or replace function "group".check_group_duel_pair_insert()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_status text;
  v_closed timestamptz;
begin
  select d.status, d.closed_at
    into v_status, v_closed
    from "group".group_duel_days d
   where d.id = new.day_id
     for update;
  if not found then
    return new;  -- the foreign key reports the missing day
  end if;

  if v_status <> 'settled' then
    raise exception 'day % is cancelled: it has no pairs', new.day_id
      using errcode = 'check_violation',
            constraint = 'group_duel_pairs_settled_day';
  end if;

  if v_closed <> now() then
    raise exception 'the pairs of day % are written with the day', new.day_id
      using errcode = 'check_violation',
            constraint = 'group_duel_pairs_with_their_day';
  end if;

  if exists (
    select 1
      from "group".group_duel_pairs p
     where p.day_id = new.day_id
       and (p.first_user_id in (new.first_user_id, new.second_user_id)
            or p.second_user_id in (new.first_user_id, new.second_user_id))
  ) then
    raise exception 'a member meets one opponent per day (day %)', new.day_id
      using errcode = 'check_violation',
            constraint = 'group_duel_pairs_once_per_day';
  end if;

  if exists (
    select 1
      from "group".group_duel_days d
     where d.id = new.day_id
       and d.resting_user_id in (new.first_user_id, new.second_user_id)
  ) then
    raise exception 'the member who rests on day % has no pair', new.day_id
      using errcode = 'check_violation',
            constraint = 'group_duel_pairs_not_resting';
  end if;
  return new;
end;
$$;

drop trigger if exists group_duel_pairs_check_insert
  on "group".group_duel_pairs;
create trigger group_duel_pairs_check_insert
  before insert on "group".group_duel_pairs
  for each row
  execute function "group".check_group_duel_pair_insert();

-- ---------------------------------------------------------------------------
-- Guards: nothing is changed, and rows leave only with their group
-- ---------------------------------------------------------------------------

-- The four tables are written once. The constraint name says which table
-- refused: group_duel_cycles_unchanged, group_duel_members_unchanged, and so
-- on.
create or replace function "group".reject_group_duel_update()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception 'a row of % is never changed', tg_table_name
    using errcode = 'check_violation',
          constraint = tg_table_name::text || '_unchanged';
  return new;
end;
$$;

drop trigger if exists group_duel_cycles_check_update
  on "group".group_duel_cycles;
create trigger group_duel_cycles_check_update
  before update on "group".group_duel_cycles
  for each row
  execute function "group".reject_group_duel_update();

drop trigger if exists group_duel_members_check_update
  on "group".group_duel_members;
create trigger group_duel_members_check_update
  before update on "group".group_duel_members
  for each row
  execute function "group".reject_group_duel_update();

drop trigger if exists group_duel_days_check_update
  on "group".group_duel_days;
create trigger group_duel_days_check_update
  before update on "group".group_duel_days
  for each row
  execute function "group".reject_group_duel_update();

drop trigger if exists group_duel_pairs_check_update
  on "group".group_duel_pairs;
create trigger group_duel_pairs_check_update
  before update on "group".group_duel_pairs
  for each row
  execute function "group".reject_group_duel_update();

-- Each row leaves only with its parent: a cycle with its group, the roster,
-- the days and the pairs with their cycle. When the parent is gone (deleting
-- a group takes its cycles, and they take the rest) there is nothing left to
-- protect.
create or replace function "group".check_group_duel_cycle_delete()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if exists (select 1 from "group".groups g
              where g.id = old.group_id) then
    raise exception 'group % keeps its duel cycles', old.group_id
      using errcode = 'check_violation',
            constraint = 'group_duel_cycles_kept';
  end if;
  return old;
end;
$$;

drop trigger if exists group_duel_cycles_check_delete
  on "group".group_duel_cycles;
create trigger group_duel_cycles_check_delete
  before delete on "group".group_duel_cycles
  for each row
  execute function "group".check_group_duel_cycle_delete();

create or replace function "group".check_group_duel_member_delete()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if exists (select 1 from "group".group_duel_cycles c
              where c.id = old.cycle_id) then
    raise exception 'cycle % keeps its roster', old.cycle_id
      using errcode = 'check_violation',
            constraint = 'group_duel_members_kept';
  end if;
  return old;
end;
$$;

drop trigger if exists group_duel_members_check_delete
  on "group".group_duel_members;
create trigger group_duel_members_check_delete
  before delete on "group".group_duel_members
  for each row
  execute function "group".check_group_duel_member_delete();

create or replace function "group".check_group_duel_day_delete()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if exists (select 1 from "group".group_duel_cycles c
              where c.id = old.cycle_id) then
    raise exception 'cycle % keeps its days', old.cycle_id
      using errcode = 'check_violation',
            constraint = 'group_duel_days_kept';
  end if;
  return old;
end;
$$;

drop trigger if exists group_duel_days_check_delete
  on "group".group_duel_days;
create trigger group_duel_days_check_delete
  before delete on "group".group_duel_days
  for each row
  execute function "group".check_group_duel_day_delete();

create or replace function "group".check_group_duel_pair_delete()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  -- A pair is deleted through its day or through a member of the roster, and
  -- either may still be there when the other one's deletion reaches it, so
  -- the question is whether its cycle is still there, as for the days.
  if exists (select 1 from "group".group_duel_cycles c
              where c.id = old.cycle_id) then
    raise exception 'cycle % keeps its pairs', old.cycle_id
      using errcode = 'check_violation',
            constraint = 'group_duel_pairs_kept';
  end if;
  return old;
end;
$$;

drop trigger if exists group_duel_pairs_check_delete
  on "group".group_duel_pairs;
create trigger group_duel_pairs_check_delete
  before delete on "group".group_duel_pairs
  for each row
  execute function "group".check_group_duel_pair_delete();

-- ---------------------------------------------------------------------------
-- Server-only
-- ---------------------------------------------------------------------------
alter table "group".group_duel_cycles enable row level security;
alter table "group".group_duel_members enable row level security;
alter table "group".group_duel_days enable row level security;
alter table "group".group_duel_pairs enable row level security;

revoke all on "group".group_duel_cycles from anon, authenticated;
revoke all on "group".group_duel_members from anon, authenticated;
revoke all on "group".group_duel_days from anon, authenticated;
revoke all on "group".group_duel_pairs from anon, authenticated;

revoke all on function "group".check_group_duel_cycle_insert()
  from public, anon, authenticated;
revoke all on function "group".check_group_duel_member_insert()
  from public, anon, authenticated;
revoke all on function "group".check_group_duel_day_insert()
  from public, anon, authenticated;
revoke all on function "group".check_group_duel_pair_insert()
  from public, anon, authenticated;
revoke all on function "group".reject_group_duel_update()
  from public, anon, authenticated;
revoke all on function "group".check_group_duel_cycle_delete()
  from public, anon, authenticated;
revoke all on function "group".check_group_duel_member_delete()
  from public, anon, authenticated;
revoke all on function "group".check_group_duel_day_delete()
  from public, anon, authenticated;
revoke all on function "group".check_group_duel_pair_delete()
  from public, anon, authenticated;

insert into ops.applied_migrations (version)
values ('0245_group_duels')
on conflict (version) do nothing;

commit;

-- Verification (read-only):
-- select version from ops.applied_migrations
--  where version = '0245_group_duels';                              -- 1 row
-- select count(*) from "group".group_duel_cycles;                   -- 0 before use
-- select count(*) from "group".group_duel_pairs;                    -- 0 before use
-- select relname, relrowsecurity from pg_class
--  where oid in ('"group".group_duel_cycles'::regclass,
--                '"group".group_duel_members'::regclass,
--                '"group".group_duel_days'::regclass,
--                '"group".group_duel_pairs'::regclass);              -- all true
