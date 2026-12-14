-- ============================================================================
-- Migration 0244: two-leg ties of the friend duel team rooms
-- (tlg01a, docs/handoff/two-leg-duels-plan.md, sections 1, 3 and 5, owner
-- decisions 2026-12-14)
--
-- ADDITIVE ONLY, plus one relaxed constraint. Two new tables
-- (gamification.friend_duel_ties, gamification.friend_duel_tie_legs) and the
-- guards that go with them. No row is written, changed or removed; no room
-- exists yet that this could touch (0242 was never applied to the live
-- database, plan section 2).
--
-- 1. Parity lifted (plan 3.e). A team room has any number of teams from 2 to 8
--    and any team size from 6 to 30. friend_duels_team_size_chk of 0242 is
--    replaced; the update guard of 0242 never tested parity, so no function
--    is replaced here. The round order (turns) of 0236 is untouched: a room
--    still needs one to run, and tlg04 uses it as the seed order of the
--    first stage.
--
-- 2. gamification.friend_duel_ties: one meeting of two teams in one stage of
--    the knockout (plan 3.f). Stage 1 is the first stage, the last stage is
--    the final; a room of up to 8 teams has at most 3. A tie with no second
--    team is a BYE: the odd team out goes through, the tie is born decided
--    ('bye') and is never touched again. A team enters stage n > 1 only by
--    having won a tie of stage n - 1, and meets once per stage, so a loser
--    never plays again.
--
-- 3. gamification.friend_duel_tie_legs: the legs of a tie (plan 3.a, 3.c).
--    Leg 1 and leg 2 are real rounds of the room; leg 3 is the extra time,
--    a third real round, played only when the two legs end level. A leg keeps
--    the points of both teams (written once, by the server) and the team that
--    hosts it. The host is a name and a draw only (plan 3.b): the draw is made
--    once when the tie is created and is kept, and the host of the other leg
--    is the other team (a team hosts at most one leg of a tie). The extra
--    time has no host.
--
-- What the database guarantees:
--   * ties and legs belong to a gathering-over TEAM room (awaiting approval,
--     running or final), and teams belong to that room;
--   * a team is in one tie per stage, and a stage after the first is made of
--     the winners of the stage before;
--   * a tie is decided once: 'aggregate' (the two legs differ), 'extra_time'
--     (level after two legs, the third leg differs) or 'tiebreak' (still
--     level after the third leg), with the winner on the right side of the
--     totals; a bye is decided at birth;
--   * legs are born unsettled, in round order, with a host that is one of the
--     two teams; the extra time exists only after two settled legs that are
--     level; a result is written once, with both points and its time;
--   * ties and legs leave only with their room.
-- What it does NOT guarantee, on purpose: how a tie-break winner is chosen
-- (most exact results, then the monthly rank, then the lower seat: the
-- application), that every tie of a stage plays the same rounds, and that
-- the champion team of the room is the winner of the last stage.
--
-- Apply AFTER 0243 and BEFORE deploying the server that builds ties.
-- Safe to re-run.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- Parity lifted: any team count 2..8, any team size 6..30
-- ---------------------------------------------------------------------------
alter table gamification.friend_duels
  drop constraint if exists friend_duels_team_size_chk;
alter table gamification.friend_duels
  add constraint friend_duels_team_size_chk
  check (
    (mode <> 'teams' and team_size is null)
    or (mode = 'teams'
        and team_size is not null
        and team_size between 6 and 30
        and size % nullif(team_size, 0) = 0
        and size / nullif(team_size, 0) between 2 and 8)
  );

comment on column gamification.friend_duels.team_size is
  'Players per team of a team room (0242, parity lifted by 0244): 6 to 30, '
  'the leader included, the same for every team; null for an individual '
  'room.';
comment on column gamification.friend_duels.size is
  'Players of the room. Individual: even, 10 to 20, one seat each; every '
  'player meets every other once, in size - 1 rounds. Teams: teams x '
  'team_size, 2 to 8 teams (0244).';

-- ---------------------------------------------------------------------------
-- The ties
-- ---------------------------------------------------------------------------
create table if not exists gamification.friend_duel_ties (
  id             uuid        not null,
  -- Deleting a room takes its ties with it.
  duel_id        uuid        not null
    constraint friend_duel_ties_duel_id_fkey
      references gamification.friend_duels (id) on delete cascade,
  -- 1-based stage of the knockout; the last stage is the final.
  stage          smallint    not null,
  -- 0-based place of the tie inside its stage.
  place       smallint    not null,
  first_team_id  uuid        not null,
  -- Null: a bye, the first team goes through.
  second_team_id uuid,
  winner_team_id uuid,
  decided_by     text,
  decided_at     timestamptz,
  created_at     timestamptz not null default now(),
  constraint friend_duel_ties_pkey primary key (id),
  constraint friend_duel_ties_stage_chk check (stage between 1 and 3),
  constraint friend_duel_ties_place_chk check (place between 0 and 3),
  constraint friend_duel_ties_kind_chk
    check (decided_by is null
           or decided_by in ('aggregate', 'extra_time', 'tiebreak', 'bye')),
  constraint friend_duel_ties_distinct_chk
    check (second_team_id is null or second_team_id <> first_team_id),
  constraint friend_duel_ties_decided_chk
    check ((winner_team_id is null) = (decided_by is null)
           and (winner_team_id is null) = (decided_at is null)),
  constraint friend_duel_ties_winner_chk
    check (winner_team_id is null
           or winner_team_id = first_team_id
           or winner_team_id = second_team_id),
  -- A bye is a tie with no second team, decided at birth for the first team;
  -- a tie with two teams is never a bye.
  constraint friend_duel_ties_bye_chk
    check ((second_team_id is null
            and decided_by is not distinct from 'bye'
            and winner_team_id is not distinct from first_team_id)
           or (second_team_id is not null
               and decided_by is distinct from 'bye')),
  constraint friend_duel_ties_place_uniq unique (duel_id, stage, place),
  -- Lets the legs and the application point at a tie of a given room.
  constraint friend_duel_ties_duel_id_id_uniq unique (duel_id, id),
  -- Both teams are teams OF THE ROOM of the tie (a null second team, the
  -- bye, is not checked).
  constraint friend_duel_ties_first_team_fkey
    foreign key (duel_id, first_team_id)
    references gamification.friend_duel_teams (duel_id, id)
    on delete cascade,
  constraint friend_duel_ties_second_team_fkey
    foreign key (duel_id, second_team_id)
    references gamification.friend_duel_teams (duel_id, id)
    on delete cascade
);

comment on table gamification.friend_duel_ties is
  'A meeting of two teams in one stage of a team room knockout (0244), played '
  'over two legs; a tie with no second team is a bye. Server-only.';
comment on column gamification.friend_duel_ties.stage is
  '1-based stage of the knockout; the last stage is the final.';
comment on column gamification.friend_duel_ties.decided_by is
  'aggregate (the two legs differ), extra_time (level after two legs, the '
  'third leg differs), tiebreak (level after the third leg) or bye. Written '
  'once, with the winner.';

-- ---------------------------------------------------------------------------
-- The legs of a tie
-- ---------------------------------------------------------------------------
create table if not exists gamification.friend_duel_tie_legs (
  tie_id        uuid        not null
    constraint friend_duel_tie_legs_tie_id_fkey
      references gamification.friend_duel_ties (id) on delete cascade,
  -- 1 and 2: the two legs. 3: the extra time.
  leg_no        smallint    not null,
  -- The real round of the room this leg is played in.
  round_no      smallint    not null,
  -- The team that hosts the leg: a name and a draw only. Null for the extra
  -- time.
  host_team_id  uuid
    constraint friend_duel_tie_legs_host_team_id_fkey
      references gamification.friend_duel_teams (id) on delete cascade,
  -- Points of the first and the second team of the tie in this leg, written
  -- once by the server, together with the time.
  first_points  integer,
  second_points integer,
  settled_at    timestamptz,
  created_at    timestamptz not null default now(),
  constraint friend_duel_tie_legs_pkey primary key (tie_id, leg_no),
  constraint friend_duel_tie_legs_leg_no_chk check (leg_no between 1 and 3),
  constraint friend_duel_tie_legs_round_no_chk check (round_no >= 1),
  constraint friend_duel_tie_legs_host_chk
    check ((leg_no = 3) = (host_team_id is null)),
  constraint friend_duel_tie_legs_points_chk
    check ((first_points is null) = (second_points is null)
           and (first_points is null) = (settled_at is null)
           and coalesce(first_points >= 0 and second_points >= 0, true)),
  constraint friend_duel_tie_legs_tie_round_uniq unique (tie_id, round_no),
  -- A team hosts at most one leg of a tie: the host of the other leg is the
  -- other team.
  constraint friend_duel_tie_legs_tie_host_uniq unique (tie_id, host_team_id)
);

comment on table gamification.friend_duel_tie_legs is
  'A leg of a tie (0244): leg 1 and 2 are real rounds of the room, leg 3 is '
  'the extra time. Keeps the host (drawn once) and the points of both teams '
  '(written once). Server-only.';

-- ---------------------------------------------------------------------------
-- Guards: the ties
-- ---------------------------------------------------------------------------

-- A tie is built in a team room that no longer gathers and is not over; a
-- stage after the first is made of the winners of the stage before; a team
-- meets once per stage. The room row is locked while the tie is checked.
create or replace function gamification.check_friend_duel_tie_insert()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_mode    text;
  v_status  text;
  v_deleted timestamptz;
begin
  select d.mode, d.status, d.deleted_at
    into v_mode, v_status, v_deleted
    from gamification.friend_duels d
   where d.id = new.duel_id
     for update;
  if not found then
    return new;  -- the foreign key reports the missing room
  end if;
  if v_mode <> 'teams' then
    raise exception 'friend duel % is an individual room: no ties',
      new.duel_id
      using errcode = 'check_violation',
            constraint = 'friend_duel_ties_in_team_room';
  end if;
  if v_status not in ('awaiting_approval', 'running', 'final')
     or v_deleted is not null then
    raise exception 'friend duel % is not building or playing ties',
      new.duel_id
      using errcode = 'check_violation',
            constraint = 'friend_duel_ties_while_playing';
  end if;

  -- A tie with two teams is born undecided; a bye is born decided (the
  -- table's own check says how).
  if new.second_team_id is not null
     and (new.winner_team_id is not null or new.decided_by is not null) then
    raise exception 'a tie of friend duel % is born undecided', new.duel_id
      using errcode = 'check_violation',
            constraint = 'friend_duel_ties_born_undecided';
  end if;

  -- A team meets once per stage (a bye counts as meeting).
  if exists (
    select 1
      from gamification.friend_duel_ties t
     where t.duel_id = new.duel_id
       and t.stage = new.stage
       and (t.first_team_id in (new.first_team_id, new.second_team_id)
            or t.second_team_id in (new.first_team_id, new.second_team_id))
  ) then
    raise exception 'a team of friend duel % meets once per stage',
      new.duel_id
      using errcode = 'check_violation',
            constraint = 'friend_duel_ties_team_once_per_stage';
  end if;

  -- After the first stage only the winners of the stage before go on.
  if new.stage > 1 then
    if not exists (
         select 1 from gamification.friend_duel_ties p
          where p.duel_id = new.duel_id
            and p.stage = new.stage - 1
            and p.winner_team_id = new.first_team_id)
       or (new.second_team_id is not null
           and not exists (
             select 1 from gamification.friend_duel_ties p
              where p.duel_id = new.duel_id
                and p.stage = new.stage - 1
                and p.winner_team_id = new.second_team_id)) then
      raise exception
        'stage % of friend duel % is made of the winners of the stage before',
        new.stage, new.duel_id
        using errcode = 'check_violation',
              constraint = 'friend_duel_ties_winners_advance';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists friend_duel_ties_check_insert
  on gamification.friend_duel_ties;
create trigger friend_duel_ties_check_insert
  before insert on gamification.friend_duel_ties
  for each row
  execute function gamification.check_friend_duel_tie_insert();

-- A tie keeps its room, stage, place and teams; its decision is written once,
-- after both legs are settled, and agrees with the totals.
create or replace function gamification.check_friend_duel_tie_update()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_two    integer;
  v_extra  integer;
  v_a1     bigint;
  v_a2     bigint;
  v_t1     bigint;
  v_t2     bigint;
begin
  if new.duel_id <> old.duel_id
     or new.stage <> old.stage
     or new.place <> old.place
     or new.first_team_id <> old.first_team_id
     or new.second_team_id is distinct from old.second_team_id then
    raise exception 'a friend duel tie keeps its room, stage, place and teams'
      using errcode = 'check_violation',
            constraint = 'friend_duel_ties_identity_kept';
  end if;

  if new.winner_team_id is distinct from old.winner_team_id
     or new.decided_by is distinct from old.decided_by
     or new.decided_at is distinct from old.decided_at then
    if old.winner_team_id is not null then
      raise exception 'friend duel tie % keeps its decision', old.id
        using errcode = 'check_violation',
              constraint = 'friend_duel_ties_decision_kept';
    end if;

    -- a1, a2: the two legs; t1, t2: every leg, extra time included.
    select count(*) filter (where l.leg_no <= 2 and l.settled_at is not null),
           count(*) filter (where l.leg_no = 3 and l.settled_at is not null),
           coalesce(sum(l.first_points) filter (where l.leg_no <= 2), 0),
           coalesce(sum(l.second_points) filter (where l.leg_no <= 2), 0),
           coalesce(sum(l.first_points), 0),
           coalesce(sum(l.second_points), 0)
      into v_two, v_extra, v_a1, v_a2, v_t1, v_t2
      from gamification.friend_duel_tie_legs l
     where l.tie_id = new.id;

    if v_two <> 2 then
      raise exception 'friend duel tie % is decided after its two legs', old.id
        using errcode = 'check_violation',
              constraint = 'friend_duel_ties_legs_to_decide';
    end if;

    -- The CASE below is in parentheses: plpgsql ends an IF condition at the
    -- first THEN it reads, even the one inside a CASE (error 42601).
    if new.decided_by = 'aggregate' then
      if v_a1 = v_a2
         or new.winner_team_id is distinct from
            (case when v_a1 > v_a2 then new.first_team_id
                  else new.second_team_id end) then
        raise exception 'the winner of tie % is the team ahead over two legs',
          old.id
          using errcode = 'check_violation',
                constraint = 'friend_duel_ties_aggregate_winner';
      end if;
    elsif new.decided_by = 'extra_time' then
      if v_a1 <> v_a2 or v_extra <> 1 or v_t1 = v_t2
         or new.winner_team_id is distinct from
            (case when v_t1 > v_t2 then new.first_team_id
                  else new.second_team_id end) then
        raise exception
          'the winner of tie % is the team ahead after the extra time',
          old.id
          using errcode = 'check_violation',
                constraint = 'friend_duel_ties_extra_time_winner';
      end if;
    elsif new.decided_by = 'tiebreak' then
      if v_a1 <> v_a2 or v_extra <> 1 or v_t1 <> v_t2 then
        raise exception 'tie % is level after the extra time to be tie-broken',
          old.id
          using errcode = 'check_violation',
                constraint = 'friend_duel_ties_tiebreak_level';
      end if;
    else
      raise exception 'tie % is decided by its legs, not as %',
        old.id, new.decided_by
        using errcode = 'check_violation',
              constraint = 'friend_duel_ties_decision_kind';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists friend_duel_ties_check_update
  on gamification.friend_duel_ties;
create trigger friend_duel_ties_check_update
  before update on gamification.friend_duel_ties
  for each row
  execute function gamification.check_friend_duel_tie_update();

-- A tie leaves only with its room. When the room is gone (deleting a group
-- takes its rooms, as in 0235) there is nothing left to protect.
create or replace function gamification.check_friend_duel_tie_delete()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if exists (select 1 from gamification.friend_duels d
              where d.id = old.duel_id) then
    raise exception 'friend duel % keeps its ties', old.duel_id
      using errcode = 'check_violation',
            constraint = 'friend_duel_ties_kept';
  end if;
  return old;
end;
$$;

drop trigger if exists friend_duel_ties_check_delete
  on gamification.friend_duel_ties;
create trigger friend_duel_ties_check_delete
  before delete on gamification.friend_duel_ties
  for each row
  execute function gamification.check_friend_duel_tie_delete();

-- ---------------------------------------------------------------------------
-- Guards: the legs
-- ---------------------------------------------------------------------------

-- A leg is born unsettled, for an undecided tie of a live room, with a host
-- that is one of the tie's two teams, in round order. The extra time needs
-- two settled legs that are level.
create or replace function gamification.check_friend_duel_tie_leg_insert()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_duel    uuid;
  v_first   uuid;
  v_second  uuid;
  v_winner  uuid;
  v_status  text;
  v_deleted timestamptz;
  v_two     integer;
  v_a1      bigint;
  v_a2      bigint;
begin
  select t.duel_id, t.first_team_id, t.second_team_id, t.winner_team_id
    into v_duel, v_first, v_second, v_winner
    from gamification.friend_duel_ties t
   where t.id = new.tie_id
     for update;
  if not found then
    return new;  -- the foreign key reports the missing tie
  end if;
  if v_second is null then
    raise exception 'tie % is a bye: it has no legs', new.tie_id
      using errcode = 'check_violation',
            constraint = 'friend_duel_tie_legs_no_leg_for_bye';
  end if;
  if v_winner is not null then
    raise exception 'tie % is decided: it takes no more legs', new.tie_id
      using errcode = 'check_violation',
            constraint = 'friend_duel_tie_legs_tie_decided';
  end if;

  select d.status, d.deleted_at
    into v_status, v_deleted
    from gamification.friend_duels d
   where d.id = v_duel;
  if v_status not in ('awaiting_approval', 'running', 'final')
     or v_deleted is not null then
    raise exception 'friend duel % is not building or playing ties', v_duel
      using errcode = 'check_violation',
            constraint = 'friend_duel_tie_legs_while_playing';
  end if;

  if new.settled_at is not null then
    raise exception 'a leg is settled by the server later, not when it is made'
      using errcode = 'check_violation',
            constraint = 'friend_duel_tie_legs_settled_later';
  end if;

  if new.host_team_id is not null
     and new.host_team_id not in (v_first, v_second) then
    raise exception 'the host of a leg of tie % is one of its two teams',
      new.tie_id
      using errcode = 'check_violation',
            constraint = 'friend_duel_tie_legs_host_in_tie';
  end if;

  -- The legs go in the order of the rounds.
  if exists (
    select 1
      from gamification.friend_duel_tie_legs l
     where l.tie_id = new.tie_id
       and ((l.leg_no < new.leg_no and l.round_no >= new.round_no)
            or (l.leg_no > new.leg_no and l.round_no <= new.round_no))
  ) then
    raise exception 'the legs of tie % follow the order of the rounds',
      new.tie_id
      using errcode = 'check_violation',
            constraint = 'friend_duel_tie_legs_round_order';
  end if;

  -- The extra time: only after two settled legs that are level.
  if new.leg_no = 3 then
    select count(*) filter (where l.settled_at is not null),
           coalesce(sum(l.first_points), 0),
           coalesce(sum(l.second_points), 0)
      into v_two, v_a1, v_a2
      from gamification.friend_duel_tie_legs l
     where l.tie_id = new.tie_id
       and l.leg_no <= 2;
    if v_two <> 2 or v_a1 <> v_a2 then
      raise exception 'tie % has an extra time only when its two legs are level',
        new.tie_id
        using errcode = 'check_violation',
              constraint = 'friend_duel_tie_legs_extra_time_when_level';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists friend_duel_tie_legs_check_insert
  on gamification.friend_duel_tie_legs;
create trigger friend_duel_tie_legs_check_insert
  before insert on gamification.friend_duel_tie_legs
  for each row
  execute function gamification.check_friend_duel_tie_leg_insert();

-- A leg keeps its tie, number, round and host (the draw is kept); its result
-- is written once, in a live room, for an undecided tie.
create or replace function gamification.check_friend_duel_tie_leg_update()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_winner uuid;
  v_status text;
begin
  if new.tie_id <> old.tie_id
     or new.leg_no <> old.leg_no
     or new.round_no <> old.round_no
     or new.host_team_id is distinct from old.host_team_id then
    raise exception 'a friend duel leg keeps its tie, number, round and host'
      using errcode = 'check_violation',
            constraint = 'friend_duel_tie_legs_identity_kept';
  end if;

  if new.settled_at is distinct from old.settled_at
     or new.first_points is distinct from old.first_points
     or new.second_points is distinct from old.second_points then
    if old.settled_at is not null then
      raise exception 'the result of leg % of tie % is fixed',
        old.leg_no, old.tie_id
        using errcode = 'check_violation',
              constraint = 'friend_duel_tie_legs_result_kept';
    end if;
    select t.winner_team_id, d.status
      into v_winner, v_status
      from gamification.friend_duel_ties t
      join gamification.friend_duels d on d.id = t.duel_id
     where t.id = new.tie_id;
    if v_winner is not null then
      raise exception 'tie % is decided: its legs are not settled', new.tie_id
        using errcode = 'check_violation',
              constraint = 'friend_duel_tie_legs_tie_decided';
    end if;
    if v_status not in ('running', 'final') then
      raise exception 'legs are settled while the room runs, not in %',
        v_status
        using errcode = 'check_violation',
              constraint = 'friend_duel_tie_legs_settle_while_playing';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists friend_duel_tie_legs_check_update
  on gamification.friend_duel_tie_legs;
create trigger friend_duel_tie_legs_check_update
  before update on gamification.friend_duel_tie_legs
  for each row
  execute function gamification.check_friend_duel_tie_leg_update();

-- A leg leaves only with its tie (and a tie only with its room): the draw of
-- the host is made once and is kept.
create or replace function gamification.check_friend_duel_tie_leg_delete()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if exists (select 1 from gamification.friend_duel_ties t
              where t.id = old.tie_id) then
    raise exception 'tie % keeps its legs', old.tie_id
      using errcode = 'check_violation',
            constraint = 'friend_duel_tie_legs_kept';
  end if;
  return old;
end;
$$;

drop trigger if exists friend_duel_tie_legs_check_delete
  on gamification.friend_duel_tie_legs;
create trigger friend_duel_tie_legs_check_delete
  before delete on gamification.friend_duel_tie_legs
  for each row
  execute function gamification.check_friend_duel_tie_leg_delete();

-- ---------------------------------------------------------------------------
-- Server-only
-- ---------------------------------------------------------------------------
alter table gamification.friend_duel_ties enable row level security;
alter table gamification.friend_duel_tie_legs enable row level security;

revoke all on gamification.friend_duel_ties from anon, authenticated;
revoke all on gamification.friend_duel_tie_legs from anon, authenticated;

revoke all on function gamification.check_friend_duel_tie_insert()
  from public, anon, authenticated;
revoke all on function gamification.check_friend_duel_tie_update()
  from public, anon, authenticated;
revoke all on function gamification.check_friend_duel_tie_delete()
  from public, anon, authenticated;
revoke all on function gamification.check_friend_duel_tie_leg_insert()
  from public, anon, authenticated;
revoke all on function gamification.check_friend_duel_tie_leg_update()
  from public, anon, authenticated;
revoke all on function gamification.check_friend_duel_tie_leg_delete()
  from public, anon, authenticated;

insert into ops.applied_migrations (version)
values ('0244_friend_duel_ties')
on conflict (version) do nothing;

commit;

-- Verification (read-only):
-- select version from ops.applied_migrations
--  where version = '0244_friend_duel_ties';                         -- 1 row
-- select count(*) from gamification.friend_duel_ties;               -- 0 before use
-- select count(*) from gamification.friend_duel_tie_legs;           -- 0 before use
-- select relname, relrowsecurity from pg_class
--  where oid in ('gamification.friend_duel_ties'::regclass,
--                'gamification.friend_duel_tie_legs'::regclass);     -- both true
