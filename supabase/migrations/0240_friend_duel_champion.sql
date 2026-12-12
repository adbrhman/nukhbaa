-- ============================================================================
-- Migration 0240: the champion of a friend duel room
-- (fdl13b1, docs/handoff/friends-duels-plan.md, sections 19 and 22)
--
-- ADDITIVE ONLY. One new nullable column on gamification.friend_duels, one
-- check constraint and a replacement of that table's own update guard
-- (0236); no row is written, changed or removed.
--
-- * champion_id is set in the update that finishes the room, and only then:
--   a finished room has a champion, any other room has none.
-- * The champion is one of the room's players and never changes.
--
-- Apply AFTER 0236 and BEFORE deploying the server that finishes rooms.
-- Safe to re-run.
-- ============================================================================

begin;

alter table gamification.friend_duels
  add column if not exists champion_id uuid
    constraint friend_duels_champion_id_fkey
      references identity.users (id) on delete restrict;

comment on column gamification.friend_duels.champion_id is
  'The winner of the room''s final (0240), written once by the server in the '
  'update that finishes the room; null before that.';

do $$
begin
  if not exists (
    select 1 from pg_constraint
     where conname = 'friend_duels_champion_chk'
       and conrelid = 'gamification.friend_duels'::regclass
  ) then
    alter table gamification.friend_duels
      add constraint friend_duels_champion_chk
      check ((status = 'finished') = (champion_id is not null));
  end if;
end $$;

-- 0236's guard, with the champion added (marked 0240).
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
    if coalesce(cardinality(new.turns), 0) <> new.size - 1
       or (select count(distinct t)
             from unnest(new.turns) as t
            where t between 1 and new.size - 1) <> new.size - 1 then
      raise exception 'round order of friend duel % must order 1..% once each',
        old.id, new.size - 1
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

revoke all on function gamification.check_friend_duel_update()
  from public, anon, authenticated;

insert into ops.applied_migrations (version)
values ('0240_friend_duel_champion')
on conflict (version) do nothing;

commit;

-- Verification (read-only):
-- select version from ops.applied_migrations
--  where version = '0240_friend_duel_champion';                   -- 1 row
-- select data_type from information_schema.columns
--  where table_schema = 'gamification' and table_name = 'friend_duels'
--    and column_name = 'champion_id';                             -- uuid
