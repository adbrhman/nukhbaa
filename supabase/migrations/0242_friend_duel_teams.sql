-- ============================================================================
-- Migration 0242: team mode of the friend duel rooms
-- (tmd01, docs/handoff/friends-duels-plan.md, section 16, owner decisions
-- 2026-12-11 and 2026-12-13)
--
-- ADDITIVE ONLY. One new table (gamification.friend_duel_teams), three new
-- nullable or defaulted columns, and replacements of the guards and checks of
-- 0235 / 0236 / 0240 that assumed one player per seat. No row is written,
-- changed or removed; every existing room is an individual room and stays
-- exactly as it was.
--
-- What it keeps. Beside the individual room (10 to 20 players, one seat each)
-- a room may be a TEAM room: 2, 4, 6 or 8 teams, every team the same even
-- size (6 to 30, the leader included). The organizer opens the room (name,
-- number of teams, team size), each leader opens and names his team and adds
-- its players, and the room waits for the owner of the app exactly as an
-- individual room does. The round-robin of a team room runs on TEAMS: the
-- circle has one seat per team and the secret round order is as long as the
-- number of teams minus one.
--
-- 1. gamification.friend_duels gains
--      mode             'individual' (default) or 'teams';
--      team_size        players per team, null for an individual room;
--      champion_team_id the team that won the final of a team room.
--    `size` stays the number of PLAYERS (teams x team_size for a team room),
--    so "the room is full" still means members = size.
-- 2. gamification.friend_duel_teams: one row per team of a team room (its
--    leader, its name, its seat in the circle, empty until the draw).
-- 3. gamification.friend_duel_members gains team_id: the team of a player in
--    a team room, null in an individual room.
--
-- What the database guarantees for a team room (the application keeps the
-- rest):
--   * the shape: team_size even 6..30, teams even 2..8, size = teams x
--     team_size (friend_duels_team_size_chk); an individual room has no team
--     size and keeps 0235's size rule (friend_duels_size_chk);
--   * mode, team_size, size, group and creator never change;
--   * a team is opened only in a gathering team room, by a member of the
--     group, one team per leader, with a name no other team of the room has
--     (ignoring case and edge blanks), never above the number of teams;
--   * a player joins a team of his own room, once per room, never above the
--     team size (the room row is locked while he is counted); a player never
--     changes team (he leaves and joins);
--   * to leave gathering every team has exactly team_size players, its
--     leader among them, and the organizer leads one of the teams;
--   * the seat of a team is set once, while the owner reviews, inside the
--     number of teams; players of a team room have no seat of their own;
--     to run, every team has its seat and the room has its round order;
--   * a team leaves the room only while the room gathers (its players leave
--     with it); deleting a group still takes everything, as in 0235;
--   * the champion of a team room is one of its teams, written once, in the
--     update that finishes the room; an individual room keeps champion_id.
-- What it does NOT guarantee, on purpose: who adds a player to a team (the
-- application checks the leader), and the log: no new kind of action is
-- added here (a team's opening and a player's addition log 'joined').
--
-- Apply AFTER 0241 and BEFORE deploying the server that opens team rooms.
-- Safe to re-run.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- The room: mode, team size, champion team
-- ---------------------------------------------------------------------------
alter table gamification.friend_duels
  add column if not exists mode text not null default 'individual';
alter table gamification.friend_duels
  add column if not exists team_size smallint;
alter table gamification.friend_duels
  add column if not exists champion_team_id uuid;

comment on column gamification.friend_duels.mode is
  'individual (one player per seat, 0235) or teams (0242): in a team room the '
  'seats of the round-robin belong to the teams. Never changes.';
comment on column gamification.friend_duels.team_size is
  'Players per team of a team room (0242): even, 6 to 30, the leader '
  'included, the same for every team; null for an individual room.';
comment on column gamification.friend_duels.champion_team_id is
  'The team that won the final of a team room (0242), written once in the '
  'update that finishes the room; null before that and in an individual room. '
  'Not a foreign key: the update guard checks it is a team of the room.';
comment on column gamification.friend_duels.size is
  'Players of the room. Individual: even, 10 to 20, one seat each; every '
  'player meets every other once, in size - 1 rounds. Teams (0242): '
  'teams x team_size; the rounds are the number of teams minus one.';

alter table gamification.friend_duels
  drop constraint if exists friend_duels_mode_chk;
alter table gamification.friend_duels
  add constraint friend_duels_mode_chk
  check (mode in ('individual', 'teams'));

-- 0235's size rule, for individual rooms only. A team room's whole shape is
-- the next constraint, so each bad shape breaks exactly one of the two.
alter table gamification.friend_duels
  drop constraint if exists friend_duels_size_chk;
alter table gamification.friend_duels
  add constraint friend_duels_size_chk
  check (mode = 'teams' or (size between 10 and 20 and size % 2 = 0));

alter table gamification.friend_duels
  drop constraint if exists friend_duels_team_size_chk;
alter table gamification.friend_duels
  add constraint friend_duels_team_size_chk
  check (
    (mode <> 'teams' and team_size is null)
    or (mode = 'teams'
        and team_size is not null
        and team_size between 6 and 30
        and team_size % 2 = 0
        and size % nullif(team_size, 0) = 0
        and size / nullif(team_size, 0) between 2 and 8
        and (size / nullif(team_size, 0)) % 2 = 0)
  );

-- 0240's champion rule, with the champion team: a finished room has exactly
-- one kind of champion, a player (individual) or a team (teams).
alter table gamification.friend_duels
  drop constraint if exists friend_duels_champion_chk;
alter table gamification.friend_duels
  add constraint friend_duels_champion_chk
  check ((status = 'finished')
         = (champion_id is not null or champion_team_id is not null));

alter table gamification.friend_duels
  drop constraint if exists friend_duels_champion_mode_chk;
alter table gamification.friend_duels
  add constraint friend_duels_champion_mode_chk
  check ((mode <> 'teams' and champion_team_id is null)
         or (mode = 'teams' and champion_id is null));

-- ---------------------------------------------------------------------------
-- The teams of a team room
-- ---------------------------------------------------------------------------
create table if not exists gamification.friend_duel_teams (
  id         uuid        not null,
  -- Deleting a room takes its teams with it, as it takes its players.
  duel_id    uuid        not null
    constraint friend_duel_teams_duel_id_fkey
      references gamification.friend_duels (id) on delete cascade,
  leader_id  uuid        not null
    constraint friend_duel_teams_leader_id_fkey
      references identity.users (id) on delete restrict,
  name       text        not null,
  -- 0-based seat of the circle: empty until the draw at approval, set once.
  slot       smallint,
  created_at timestamptz not null default now(),
  constraint friend_duel_teams_pkey primary key (id),
  constraint friend_duel_teams_name_len_chk
    check (char_length(btrim(name)) between 1 and 40),
  constraint friend_duel_teams_slot_nonneg
    check (slot is null or slot >= 0),
  constraint friend_duel_teams_duel_slot_uniq unique (duel_id, slot),
  constraint friend_duel_teams_leader_uniq unique (duel_id, leader_id),
  -- Lets friend_duel_members point at a team OF ITS OWN ROOM.
  constraint friend_duel_teams_duel_id_id_uniq unique (duel_id, id)
);

comment on table gamification.friend_duel_teams is
  'A team of a friend duel team room (0242): its leader, its name and its '
  'seat in the circle (empty until the draw at approval). Server-only.';

-- Two teams of one room never share a name (case and edge blanks ignored).
create unique index if not exists friend_duel_teams_name_uniq
  on gamification.friend_duel_teams (duel_id, lower(btrim(name)));

-- ---------------------------------------------------------------------------
-- The team of a player
-- ---------------------------------------------------------------------------
alter table gamification.friend_duel_members
  add column if not exists team_id uuid;

comment on column gamification.friend_duel_members.team_id is
  'The team of the player in a team room (0242), a team of the same room; '
  'null in an individual room. Never changes.';

do $$
begin
  if not exists (
    select 1 from pg_constraint
     where conname = 'friend_duel_members_team_fkey'
       and conrelid = 'gamification.friend_duel_members'::regclass
  ) then
    alter table gamification.friend_duel_members
      add constraint friend_duel_members_team_fkey
      foreign key (duel_id, team_id)
      references gamification.friend_duel_teams (duel_id, id)
      on delete cascade;
  end if;
end $$;

create index if not exists friend_duel_members_team_idx
  on gamification.friend_duel_members (team_id)
  where team_id is not null;

-- ---------------------------------------------------------------------------
-- Guards: the room
-- ---------------------------------------------------------------------------

-- 0240's guard, with the team room added (marked 0242).
create or replace function gamification.check_friend_duel_update()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_members integer;
  v_drawn   integer;
  v_full    integer;
  -- 0242: seats of the circle: the players of an individual room, the teams
  -- of a team room. The round order has v_seats - 1 turns.
  v_seats   integer;
begin
  if new.group_id <> old.group_id
     or new.creator_id <> old.creator_id
     or new.size <> old.size
     or new.mode <> old.mode
     or new.team_size is distinct from old.team_size then
    raise exception 'friend duel % keeps its group, creator, mode and size',
      old.id
      using errcode = 'check_violation',
            constraint = 'friend_duels_identity_kept';
  end if;

  if new.mode = 'teams' then
    v_seats := new.size / new.team_size;
  else
    v_seats := new.size;
  end if;

  -- 0236: the round order is set once, at review, and is a permutation.
  if new.turns is distinct from old.turns then
    if old.turns is not null then
      raise exception 'friend duel % keeps its round order', old.id
        using errcode = 'check_violation',
              constraint = 'friend_duels_turns_kept';
    end if;
    if old.status <> 'awaiting_approval'
       or new.status not in ('awaiting_approval', 'running') then
      raise exception 'the round order of friend duel % is drawn at approval',
        old.id
        using errcode = 'check_violation',
              constraint = 'friend_duels_turns_at_approval';
    end if;
    if coalesce(cardinality(new.turns), 0) <> v_seats - 1
       or (select count(distinct t)
             from unnest(new.turns) as t
            where t between 1 and v_seats - 1) <> v_seats - 1 then
      raise exception 'round order of friend duel % must order 1..% once each',
        old.id, v_seats - 1
        using errcode = 'check_violation',
              constraint = 'friend_duels_turns_order';
    end if;
  end if;

  -- 0240: the champion is one of the room's players, written once.
  if new.champion_id is distinct from old.champion_id then
    if old.champion_id is not null then
      raise exception 'friend duel % keeps its champion', old.id
        using errcode = 'check_violation',
              constraint = 'friend_duels_champion_kept';
    end if;
    if not exists (
      select 1 from gamification.friend_duel_members m
       where m.duel_id = new.id and m.user_id = new.champion_id
    ) then
      raise exception 'the champion of friend duel % is one of its players',
        new.id
        using errcode = 'check_violation',
              constraint = 'friend_duels_champion_is_player';
    end if;
  end if;

  -- 0242: the champion team is one of the room's teams, written once.
  if new.champion_team_id is distinct from old.champion_team_id then
    if old.champion_team_id is not null then
      raise exception 'friend duel % keeps its champion team', old.id
        using errcode = 'check_violation',
              constraint = 'friend_duels_champion_team_kept';
    end if;
    if not exists (
      select 1 from gamification.friend_duel_teams t
       where t.id = new.champion_team_id and t.duel_id = new.id
    ) then
      raise exception 'the champion team of friend duel % is one of its teams',
        new.id
        using errcode = 'check_violation',
              constraint = 'friend_duels_champion_is_team';
    end if;
  end if;

  if new.status <> old.status then
    if not (
      (old.status = 'gathering'
        and new.status in ('awaiting_approval', 'cancelled'))
      or (old.status = 'awaiting_approval'
        and new.status in ('gathering', 'running', 'rejected', 'cancelled'))
      or (old.status = 'running' and new.status = 'final')
      or (old.status = 'final' and new.status = 'finished')
    ) then
      raise exception 'friend duel % cannot go from % to %',
        old.id, old.status, new.status
        using errcode = 'check_violation',
              constraint = 'friend_duels_status_order';
    end if;

    if new.status in ('awaiting_approval', 'running') then
      select count(*)
        into v_members
        from gamification.friend_duel_members m
       where m.duel_id = new.id;
      if v_members <> new.size then
        raise exception 'friend duel % has % of % players',
          new.id, v_members, new.size
          using errcode = 'check_violation',
                constraint = 'friend_duels_full_to_advance';
      end if;

      if new.mode = 'teams' then
        -- 0242: every team has exactly team_size players, its leader among
        -- them, and the organizer leads one of the teams.
        select count(*)
          into v_full
          from gamification.friend_duel_teams t
         where t.duel_id = new.id
           and (select count(*)
                  from gamification.friend_duel_members m
                 where m.team_id = t.id) = new.team_size
           and exists (select 1
                         from gamification.friend_duel_members m
                        where m.team_id = t.id
                          and m.user_id = t.leader_id);
        if v_full <> v_seats then
          raise exception
            'friend duel % has % of % full teams led by one of their players',
            new.id, v_full, v_seats
            using errcode = 'check_violation',
                  constraint = 'friend_duels_teams_full_to_advance';
        end if;
        if not exists (
          select 1 from gamification.friend_duel_teams t
           where t.duel_id = new.id and t.leader_id = new.creator_id
        ) then
          raise exception 'the organizer of friend duel % leads none of its teams',
            new.id
            using errcode = 'check_violation',
                  constraint = 'friend_duels_creator_leads_team';
        end if;
        if new.status = 'running' then
          select count(t.slot)
            into v_drawn
            from gamification.friend_duel_teams t
           where t.duel_id = new.id;
        end if;
      elsif new.status = 'running' then
        select count(m.slot)
          into v_drawn
          from gamification.friend_duel_members m
         where m.duel_id = new.id;
      end if;

      if new.status = 'running' and v_drawn <> v_seats then
        raise exception 'friend duel % has % of % seats drawn',
          new.id, v_drawn, v_seats
          using errcode = 'check_violation',
                constraint = 'friend_duels_drawn_to_run';
      end if;
      -- 0236: no round order, no running room.
      if new.status = 'running' and new.turns is null then
        raise exception 'friend duel % has no round order drawn', new.id
          using errcode = 'check_violation',
                constraint = 'friend_duels_turns_to_run';
      end if;
    end if;
  end if;
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- Guards: the players
-- ---------------------------------------------------------------------------

-- 0235's guard, with the team added (marked 0242). The room row is locked
-- while the player is counted, so two players cannot take the last place of
-- the room or of a team.
create or replace function gamification.check_friend_duel_member_insert()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_group     uuid;
  v_size      smallint;
  v_status    text;
  v_deleted   timestamptz;
  v_mode      text;
  v_team_size smallint;
  v_count     integer;
begin
  select d.group_id, d.size, d.status, d.deleted_at, d.mode, d.team_size
    into v_group, v_size, v_status, v_deleted, v_mode, v_team_size
    from gamification.friend_duels d
   where d.id = new.duel_id
     for update;
  if not found then
    return new;  -- the foreign key reports the missing room
  end if;
  if v_status <> 'gathering' or v_deleted is not null then
    raise exception 'friend duel % is not gathering players', new.duel_id
      using errcode = 'check_violation',
            constraint = 'friend_duel_members_while_gathering';
  end if;
  if new.slot is not null then
    raise exception 'a seat is drawn at approval, not at joining'
      using errcode = 'check_violation',
            constraint = 'friend_duel_members_drawn_later';
  end if;
  if not exists (
    select 1
      from "group".group_memberships gm
     where gm.group_id = v_group
       and gm.user_id = new.user_id
  ) then
    raise exception 'player % is not a member of the group of friend duel %',
      new.user_id, new.duel_id
      using errcode = 'check_violation',
            constraint = 'friend_duel_members_in_group';
  end if;
  select count(*)
    into v_count
    from gamification.friend_duel_members m
   where m.duel_id = new.duel_id;
  if v_count >= v_size then
    raise exception 'friend duel % is full (% players)', new.duel_id, v_size
      using errcode = 'check_violation',
            constraint = 'friend_duel_members_room_full';
  end if;

  -- 0242: a player of a team room joins one team of the room, below the team
  -- size (the foreign key refuses a team of another room); a player of an
  -- individual room has no team.
  if v_mode = 'teams' then
    if new.team_id is null then
      raise exception 'a player of team room % joins a team', new.duel_id
        using errcode = 'check_violation',
              constraint = 'friend_duel_members_team_required';
    end if;
    select count(*)
      into v_count
      from gamification.friend_duel_members m
     where m.duel_id = new.duel_id
       and m.team_id = new.team_id;
    if v_count >= v_team_size then
      raise exception 'team % of friend duel % is full (% players)',
        new.team_id, new.duel_id, v_team_size
        using errcode = 'check_violation',
              constraint = 'friend_duel_members_team_full';
    end if;
  elsif new.team_id is not null then
    raise exception 'friend duel % is an individual room: no teams',
      new.duel_id
      using errcode = 'check_violation',
            constraint = 'friend_duel_members_no_team_in_individual';
  end if;
  return new;
end;
$$;

-- 0235's guard, with the team added (marked 0242): a player keeps his team,
-- and the players of a team room have no seat of their own.
create or replace function gamification.check_friend_duel_member_update()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_size   smallint;
  v_status text;
  v_mode   text;
begin
  if new.duel_id <> old.duel_id
     or new.user_id <> old.user_id
     or new.team_id is distinct from old.team_id
     or new.joined_at <> old.joined_at then
    raise exception
      'a friend duel player keeps his room, team and join time'
      using errcode = 'check_violation',
            constraint = 'friend_duel_members_identity_kept';
  end if;
  if new.slot is distinct from old.slot then
    if old.slot is not null then
      raise exception 'the seat of player % is fixed', old.user_id
        using errcode = 'check_violation',
              constraint = 'friend_duel_members_slot_kept';
    end if;
    select d.size, d.status, d.mode
      into v_size, v_status, v_mode
      from gamification.friend_duels d
     where d.id = new.duel_id;
    if v_mode = 'teams' then
      raise exception 'the seats of team room % belong to its teams',
        new.duel_id
        using errcode = 'check_violation',
              constraint = 'friend_duel_members_no_seat_in_team_room';
    end if;
    if v_status <> 'awaiting_approval' then
      raise exception 'seats of friend duel % are drawn at approval',
        new.duel_id
        using errcode = 'check_violation',
              constraint = 'friend_duel_members_draw_at_approval';
    end if;
    if new.slot >= v_size then
      raise exception 'seat % is outside a room of %', new.slot, v_size
        using errcode = 'check_violation',
              constraint = 'friend_duel_members_slot_in_size';
    end if;
  end if;
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- Guards: the teams
-- ---------------------------------------------------------------------------

-- A team is opened in a live, gathering TEAM room, by a member of its group,
-- with no seat yet, below the number of teams. The room row is locked while
-- the teams are counted.
create or replace function gamification.check_friend_duel_team_insert()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_group     uuid;
  v_size      smallint;
  v_status    text;
  v_deleted   timestamptz;
  v_mode      text;
  v_team_size smallint;
  v_count     integer;
begin
  select d.group_id, d.size, d.status, d.deleted_at, d.mode, d.team_size
    into v_group, v_size, v_status, v_deleted, v_mode, v_team_size
    from gamification.friend_duels d
   where d.id = new.duel_id
     for update;
  if not found then
    return new;  -- the foreign key reports the missing room
  end if;
  if v_mode <> 'teams' then
    raise exception 'friend duel % is an individual room: no teams',
      new.duel_id
      using errcode = 'check_violation',
            constraint = 'friend_duel_teams_in_team_room';
  end if;
  if v_status <> 'gathering' or v_deleted is not null then
    raise exception 'friend duel % is not gathering teams', new.duel_id
      using errcode = 'check_violation',
            constraint = 'friend_duel_teams_while_gathering';
  end if;
  if new.slot is not null then
    raise exception 'a team seat is drawn at approval, not at opening'
      using errcode = 'check_violation',
            constraint = 'friend_duel_teams_drawn_later';
  end if;
  if not exists (
    select 1
      from "group".group_memberships gm
     where gm.group_id = v_group
       and gm.user_id = new.leader_id
  ) then
    raise exception 'leader % is not a member of the group of friend duel %',
      new.leader_id, new.duel_id
      using errcode = 'check_violation',
            constraint = 'friend_duel_teams_leader_in_group';
  end if;
  select count(*)
    into v_count
    from gamification.friend_duel_teams t
   where t.duel_id = new.duel_id;
  if v_count >= v_size / v_team_size then
    raise exception 'friend duel % already has its % teams',
      new.duel_id, v_size / v_team_size
      using errcode = 'check_violation',
            constraint = 'friend_duel_teams_room_full';
  end if;
  return new;
end;
$$;

drop trigger if exists friend_duel_teams_check_insert
  on gamification.friend_duel_teams;
create trigger friend_duel_teams_check_insert
  before insert on gamification.friend_duel_teams
  for each row
  execute function gamification.check_friend_duel_team_insert();

-- A team keeps its room and its leader; its seat is set once, while the owner
-- reviews the room, inside the number of teams. The name is the
-- application's to change.
create or replace function gamification.check_friend_duel_team_update()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_size      smallint;
  v_team_size smallint;
  v_status    text;
begin
  if new.duel_id <> old.duel_id
     or new.leader_id <> old.leader_id then
    raise exception 'a friend duel team keeps its room and its leader'
      using errcode = 'check_violation',
            constraint = 'friend_duel_teams_identity_kept';
  end if;
  if new.slot is distinct from old.slot then
    if old.slot is not null then
      raise exception 'the seat of team % is fixed', old.id
        using errcode = 'check_violation',
              constraint = 'friend_duel_teams_slot_kept';
    end if;
    select d.size, d.team_size, d.status
      into v_size, v_team_size, v_status
      from gamification.friend_duels d
     where d.id = new.duel_id;
    if v_status <> 'awaiting_approval' then
      raise exception 'team seats of friend duel % are drawn at approval',
        new.duel_id
        using errcode = 'check_violation',
              constraint = 'friend_duel_teams_draw_at_approval';
    end if;
    if new.slot >= v_size / v_team_size then
      raise exception 'seat % is outside a room of % teams',
        new.slot, v_size / v_team_size
        using errcode = 'check_violation',
              constraint = 'friend_duel_teams_slot_in_count';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists friend_duel_teams_check_update
  on gamification.friend_duel_teams;
create trigger friend_duel_teams_check_update
  before update on gamification.friend_duel_teams
  for each row
  execute function gamification.check_friend_duel_team_update();

-- A team is removed (its players with it) only while its room gathers. When
-- the room itself is gone (deleting a group takes its rooms, their teams and
-- their players, as in 0235) there is nothing left to protect.
create or replace function gamification.check_friend_duel_team_delete()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_status text;
begin
  select d.status
    into v_status
    from gamification.friend_duels d
   where d.id = old.duel_id;
  if found and v_status <> 'gathering' then
    raise exception 'friend duel % keeps its teams once it stops gathering',
      old.duel_id
      using errcode = 'check_violation',
            constraint = 'friend_duel_teams_delete_while_gathering';
  end if;
  return old;
end;
$$;

drop trigger if exists friend_duel_teams_check_delete
  on gamification.friend_duel_teams;
create trigger friend_duel_teams_check_delete
  before delete on gamification.friend_duel_teams
  for each row
  execute function gamification.check_friend_duel_team_delete();

-- ---------------------------------------------------------------------------
-- Server-only
-- ---------------------------------------------------------------------------
alter table gamification.friend_duel_teams enable row level security;

revoke all on gamification.friend_duel_teams from anon, authenticated;

revoke all on function gamification.check_friend_duel_update()
  from public, anon, authenticated;
revoke all on function gamification.check_friend_duel_member_insert()
  from public, anon, authenticated;
revoke all on function gamification.check_friend_duel_member_update()
  from public, anon, authenticated;
revoke all on function gamification.check_friend_duel_team_insert()
  from public, anon, authenticated;
revoke all on function gamification.check_friend_duel_team_update()
  from public, anon, authenticated;
revoke all on function gamification.check_friend_duel_team_delete()
  from public, anon, authenticated;

insert into ops.applied_migrations (version)
values ('0242_friend_duel_teams')
on conflict (version) do nothing;

commit;

-- Verification (read-only):
-- select version from ops.applied_migrations
--  where version = '0242_friend_duel_teams';                       -- 1 row
-- select mode, count(*) from gamification.friend_duels
--  group by mode;                                  -- individual only, before use
-- select count(*) from gamification.friend_duel_teams;           -- 0 before use
-- select relrowsecurity from pg_class
--  where oid = 'gamification.friend_duel_teams'::regclass;        -- true
