-- ============================================================================
-- Migration 0235: friend duel rooms, inside a group
-- (fdl01, docs/handoff/friends-duels-plan.md, owner decisions 2026-12-10)
--
-- ADDITIVE ONLY. Three new tables, their guard functions and triggers; no
-- existing table, row or function is changed or removed.
--
-- What it keeps. A member of a group opens a room for the members of his
-- group, 10 to 20 players (even). When the room is full the owner of the app
-- reviews it and approves or rejects it. An approved room is drawn into
-- seats and plays a round-robin on the head-to-head league's rounds, then a
-- final. Nothing here touches the ledger, the badges, the monthly ranking or
-- the official duels; the plan's "out of scope" list stands.
--
-- 1. gamification.friend_duels        one row per room.
-- 2. gamification.friend_duel_members one row per player of a room; the
--                                     seat (slot) stays empty until the draw.
-- 3. gamification.friend_duel_actions append-only log of who did what to a
--                                     room, and when.
--
-- Room status, in order:  gathering -> awaiting_approval -> running ->
-- final -> finished. Beside it: cancelled (by the creator, before the owner
-- approves), rejected (by the owner). `suspended_at` and `deleted_at` are
-- not statuses: a suspended room keeps its status and is resumed from the
-- next round (the log's suspended/resumed times say which rounds passed);
-- a deleted room is only hidden, its rows and log stay.
--
-- What the database guarantees (the application keeps the rest):
--   * the size is even, 10 to 20;
--   * a room is born gathering, by a member of its group;
--   * a player joins only a gathering room, only if he is a member of its
--     group, only once, and never above the size (the room row is locked
--     while he is counted, so two players cannot take the last place);
--   * a room moves only forward (the order above; a room that was full may
--     go back to gathering when a player leaves), is full to leave
--     gathering, and has every seat drawn to run;
--   * the seat of a player is set once, only while the owner reviews, and
--     lies inside the room;
--   * the group, the creator and the size of a room never change;
--   * a player has at most ONE unfinished room as its creator (the plan's
--     "one room per creator"; joining is not limited);
--   * the log is append-only.
-- What it does NOT guarantee, on purpose: who the approver is (the server
-- checks the owner seat, admin.active_owners), and removing a player from a
-- room (a player who leaves his GROUP keeps his seat and counts as absent,
-- so no foreign key ties a seat to the group membership after the join).
--
-- When the first round is, is not stored: it is the first round of the
-- head-to-head league whose first kickoff comes after `approved_at`, found
-- when the schedule is read (the round may not be approved yet when the
-- owner approves the room, so no round id can be kept).
--
-- Server-only, like 0224 and 0232: RLS on, nothing granted to anon or
-- authenticated. Nothing reads or writes these tables yet: apply it BEFORE
-- deploying the server that will (fdl12). Safe to re-run.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- The rooms
-- ---------------------------------------------------------------------------
create table if not exists gamification.friend_duels (
  id           uuid        primary key,
  -- Deleting a group takes its rooms and their seats with it, as it takes
  -- everything else of the group (0007, 0008, 0009, 0020, 0097). The log
  -- below outlives the room.
  group_id     uuid        not null
    constraint friend_duels_group_id_fkey
      references "group".groups (id) on delete cascade,
  creator_id   uuid        not null
    constraint friend_duels_creator_id_fkey
      references identity.users (id) on delete restrict,
  name         text        not null,
  -- Seats of the round-robin. Even, so every round pairs every seat.
  size         smallint    not null,
  status       text        not null default 'gathering',
  -- Who approved the room and when; both set together, and only for a room
  -- that was approved (running, final, finished).
  approved_by  uuid
    constraint friend_duels_approved_by_fkey
      references identity.users (id) on delete restrict,
  approved_at  timestamptz,
  suspended_at timestamptz,
  deleted_at   timestamptz,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  constraint friend_duels_name_len_chk
    check (char_length(btrim(name)) between 1 and 80),
  constraint friend_duels_size_chk
    check (size between 10 and 20 and size % 2 = 0),
  constraint friend_duels_status_chk
    check (status in ('gathering', 'awaiting_approval', 'running', 'final',
                      'finished', 'cancelled', 'rejected')),
  constraint friend_duels_approval_chk
    check ((approved_by is null) = (approved_at is null)),
  constraint friend_duels_approved_state_chk
    check ((status in ('running', 'final', 'finished'))
           = (approved_at is not null))
);

comment on table gamification.friend_duels is
  'Friend duel rooms inside a group (0235): 10 to 20 players of one group, '
  'approved by the owner of the app, then a round-robin and a final. '
  'Server-only.';
comment on column gamification.friend_duels.size is
  'Seats of the round-robin: even, 10 to 20. Every player meets every other '
  'once, in size - 1 rounds.';
comment on column gamification.friend_duels.status is
  'gathering, awaiting_approval, running, final, finished, cancelled or '
  'rejected. Suspended and deleted are the two timestamps, not statuses.';
comment on column gamification.friend_duels.approved_at is
  'When the owner approved the room (and drew the seats). The first round is '
  'the first head-to-head round whose first kickoff is after this instant.';
comment on column gamification.friend_duels.suspended_at is
  'Set while the owner has the room suspended; null otherwise. The rounds '
  'that pass while it is set are not counted (see friend_duel_actions).';
comment on column gamification.friend_duels.deleted_at is
  'Set when the owner deletes the room: it is hidden, never removed.';

-- At most one unfinished room per creator. A room is finished for this when
-- it ended (finished), was cancelled or rejected, or was deleted.
create unique index if not exists friend_duels_one_open_per_creator
  on gamification.friend_duels (creator_id)
  where status in ('gathering', 'awaiting_approval', 'running', 'final')
    and deleted_at is null;

create index if not exists friend_duels_group_idx
  on gamification.friend_duels (group_id, created_at desc);

drop trigger if exists friend_duels_set_updated_at
  on gamification.friend_duels;
create trigger friend_duels_set_updated_at
  before update on gamification.friend_duels
  for each row
  execute function identity.set_updated_at();

-- ---------------------------------------------------------------------------
-- The players of a room
-- ---------------------------------------------------------------------------
create table if not exists gamification.friend_duel_members (
  duel_id   uuid        not null
    constraint friend_duel_members_duel_id_fkey
      references gamification.friend_duels (id) on delete cascade,
  user_id   uuid        not null
    constraint friend_duel_members_user_id_fkey
      references identity.users (id) on delete restrict,
  -- 0-based seat of the round-robin: empty until the draw at approval, set
  -- once, then fixed for the whole room.
  slot      smallint,
  joined_at timestamptz not null default now(),
  constraint friend_duel_members_pkey primary key (duel_id, user_id),
  constraint friend_duel_members_duel_slot_uniq unique (duel_id, slot),
  constraint friend_duel_members_slot_nonneg
    check (slot is null or slot >= 0)
);

comment on table gamification.friend_duel_members is
  'A player of a friend duel room (0235). The slot is empty until the draw '
  'at approval. A player who leaves the group keeps his seat. Server-only.';

-- "Which rooms am I in".
create index if not exists friend_duel_members_user_idx
  on gamification.friend_duel_members (user_id);

-- ---------------------------------------------------------------------------
-- The log of what was done to a room
-- ---------------------------------------------------------------------------
create table if not exists gamification.friend_duel_actions (
  id          bigint      generated always as identity primary key,
  -- No foreign key: the log outlives the room (a deleted group takes its
  -- rooms with it, and must not take with them who approved or deleted
  -- one). A trigger below refuses a row for a room that does not exist.
  duel_id     uuid        not null,
  action      text        not null,
  -- The account that did it: the creator, the player, or the owner.
  actor_id    uuid        not null
    constraint friend_duel_actions_actor_id_fkey
      references identity.users (id) on delete restrict,
  occurred_at timestamptz not null default now(),
  constraint friend_duel_actions_action_check
    check (action in ('created', 'joined', 'left', 'filled', 'cancelled',
                      'approved', 'rejected', 'suspended', 'resumed',
                      'deleted'))
);

comment on table gamification.friend_duel_actions is
  'Every action on a friend duel room (0235): who, what and when; '
  'append-only. suspended and resumed times say which rounds a suspended '
  'room did not count. Server-only.';

create index if not exists friend_duel_actions_duel_idx
  on gamification.friend_duel_actions (duel_id, id);

-- ---------------------------------------------------------------------------
-- Guards
-- ---------------------------------------------------------------------------

-- A room is born gathering, not suspended, not deleted, by a member of its
-- group.
create or replace function gamification.check_friend_duel_insert()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.status <> 'gathering'
     or new.suspended_at is not null
     or new.deleted_at is not null then
    raise exception 'friend duel % must be born gathering, live', new.id
      using errcode = 'check_violation',
            constraint = 'friend_duels_born_gathering';
  end if;
  if not exists (
    select 1
      from "group".group_memberships gm
     where gm.group_id = new.group_id
       and gm.user_id = new.creator_id
  ) then
    raise exception 'friend duel % creator is not a member of the group',
      new.id
      using errcode = 'check_violation',
            constraint = 'friend_duels_creator_in_group';
  end if;
  return new;
end;
$$;

drop trigger if exists friend_duels_check_insert
  on gamification.friend_duels;
create trigger friend_duels_check_insert
  before insert on gamification.friend_duels
  for each row
  execute function gamification.check_friend_duel_insert();

-- A room keeps its group, creator and size; it moves only forward; it is
-- full to leave gathering and has every seat drawn to run.
create or replace function gamification.check_friend_duel_update()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_members integer;
  v_drawn   integer;
begin
  if new.group_id <> old.group_id
     or new.creator_id <> old.creator_id
     or new.size <> old.size then
    raise exception 'friend duel % keeps its group, creator and size', old.id
      using errcode = 'check_violation',
            constraint = 'friend_duels_identity_kept';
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
      select count(*), count(m.slot)
        into v_members, v_drawn
        from gamification.friend_duel_members m
       where m.duel_id = new.id;
      if v_members <> new.size then
        raise exception 'friend duel % has % of % players',
          new.id, v_members, new.size
          using errcode = 'check_violation',
                constraint = 'friend_duels_full_to_advance';
      end if;
      if new.status = 'running' and v_drawn <> new.size then
        raise exception 'friend duel % has % of % seats drawn',
          new.id, v_drawn, new.size
          using errcode = 'check_violation',
                constraint = 'friend_duels_drawn_to_run';
      end if;
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists friend_duels_check_update
  on gamification.friend_duels;
create trigger friend_duels_check_update
  before update on gamification.friend_duels
  for each row
  execute function gamification.check_friend_duel_update();

-- A player joins a live, gathering room of his own group, once, with no
-- seat yet, below the size. The room row is locked while he is counted.
create or replace function gamification.check_friend_duel_member_insert()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_group   uuid;
  v_size    smallint;
  v_status  text;
  v_deleted timestamptz;
  v_count   integer;
begin
  select d.group_id, d.size, d.status, d.deleted_at
    into v_group, v_size, v_status, v_deleted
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
  return new;
end;
$$;

drop trigger if exists friend_duel_members_check_insert
  on gamification.friend_duel_members;
create trigger friend_duel_members_check_insert
  before insert on gamification.friend_duel_members
  for each row
  execute function gamification.check_friend_duel_member_insert();

-- A seat row keeps its room, player and join time; its seat is set once,
-- while the owner reviews the room, inside the room.
create or replace function gamification.check_friend_duel_member_update()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_size   smallint;
  v_status text;
begin
  if new.duel_id <> old.duel_id
     or new.user_id <> old.user_id
     or new.joined_at <> old.joined_at then
    raise exception 'a friend duel player keeps his room and join time'
      using errcode = 'check_violation',
            constraint = 'friend_duel_members_identity_kept';
  end if;
  if new.slot is distinct from old.slot then
    if old.slot is not null then
      raise exception 'the seat of player % is fixed', old.user_id
        using errcode = 'check_violation',
              constraint = 'friend_duel_members_slot_kept';
    end if;
    select d.size, d.status
      into v_size, v_status
      from gamification.friend_duels d
     where d.id = new.duel_id;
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

drop trigger if exists friend_duel_members_check_update
  on gamification.friend_duel_members;
create trigger friend_duel_members_check_update
  before update on gamification.friend_duel_members
  for each row
  execute function gamification.check_friend_duel_member_update();

-- The log takes a row only for a room that exists.
create or replace function gamification.check_friend_duel_action_insert()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if not exists (
    select 1 from gamification.friend_duels d where d.id = new.duel_id
  ) then
    raise exception 'friend duel % does not exist', new.duel_id
      using errcode = 'foreign_key_violation',
            constraint = 'friend_duel_actions_duel_exists';
  end if;
  return new;
end;
$$;

drop trigger if exists friend_duel_actions_check_insert
  on gamification.friend_duel_actions;
create trigger friend_duel_actions_check_insert
  before insert on gamification.friend_duel_actions
  for each row
  execute function gamification.check_friend_duel_action_insert();

-- The log is append-only.
create or replace function gamification.reject_friend_duel_action_mutation()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception
    'gamification.friend_duel_actions is append-only: % is forbidden', tg_op
    using errcode = 'check_violation';
end;
$$;

drop trigger if exists friend_duel_actions_reject_mutation
  on gamification.friend_duel_actions;
create trigger friend_duel_actions_reject_mutation
  before update or delete on gamification.friend_duel_actions
  for each row
  execute function gamification.reject_friend_duel_action_mutation();

-- ---------------------------------------------------------------------------
-- Server-only
-- ---------------------------------------------------------------------------
alter table gamification.friend_duels enable row level security;
alter table gamification.friend_duel_members enable row level security;
alter table gamification.friend_duel_actions enable row level security;

revoke all on gamification.friend_duels from anon, authenticated;
revoke all on gamification.friend_duel_members from anon, authenticated;
revoke all on gamification.friend_duel_actions from anon, authenticated;

revoke all on function gamification.check_friend_duel_insert()
  from public, anon, authenticated;
revoke all on function gamification.check_friend_duel_update()
  from public, anon, authenticated;
revoke all on function gamification.check_friend_duel_member_insert()
  from public, anon, authenticated;
revoke all on function gamification.check_friend_duel_member_update()
  from public, anon, authenticated;
revoke all on function gamification.check_friend_duel_action_insert()
  from public, anon, authenticated;
revoke all on function gamification.reject_friend_duel_action_mutation()
  from public, anon, authenticated;

insert into ops.applied_migrations (version)
values ('0235_friend_duels')
on conflict (version) do nothing;

commit;

-- Verification (read-only):
-- select version from ops.applied_migrations
--  where version = '0235_friend_duels';                          -- 1 row
-- select count(*) from gamification.friend_duels;                -- 0 before use
-- select relname, relrowsecurity from pg_class
--  where oid in ('gamification.friend_duels'::regclass,
--                'gamification.friend_duel_members'::regclass,
--                'gamification.friend_duel_actions'::regclass);  -- all true
