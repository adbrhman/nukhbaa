-- ============================================================================
-- Migration 0236: the secret round order of a friend duel room
-- (fdl05b, docs/handoff/friends-duels-plan.md, sections 5 and 11)
--
-- ADDITIVE ONLY. One new nullable column on gamification.friend_duels and a
-- replacement of that table's own update guard (0235); no row is written,
-- changed or removed, and no other table is touched.
--
-- Why. A room plays a round-robin on the circle method (0235, the head-to-head
-- league's own): in round n the seat s meets a seat that anyone can work out
-- from n. Left in order, every player would know his opponent of every round
-- in advance, which is exactly what 0184 stopped in the league. So the draw
-- also shuffles the order in which the rounds take the circle's turns, the
-- same way: round n plays turn turns[n]. Every pair still meets once.
--
-- * gamification.friend_duels.turns smallint[]: a permutation of
--   1 .. size - 1, written once, while the owner reviews the room (in the
--   same update that approves it, or before it). Null until then.
-- * The guard refuses: a round order that is not a permutation of
--   1 .. size - 1 (a wrong length, a repeat, a value outside the range, a
--   null inside); one set at any time but while the room awaits approval and
--   stays so or starts running; one changed or cleared once set; and a room
--   that runs without one (as it does not run without every seat drawn).
-- * It is server-only like the rest of the room: the column is never sent to
--   a client (the DTOs of fdl05 have no field for it), and the tables stay
--   unreadable by anon and authenticated (0235).
--
-- Apply AFTER 0235 and BEFORE deploying the server that approves rooms
-- (fdl08, fdl12). Safe to re-run.
-- ============================================================================

begin;

alter table gamification.friend_duels
  add column if not exists turns smallint[];

comment on column gamification.friend_duels.turns is
  'The secret order in which the rounds of the room take the turns of the '
  'round-robin (0236): round n plays turn turns[n]. A permutation of '
  '1 .. size - 1, written once while the owner reviews the room; null before '
  'that. Server-only; never sent to a client.';

-- 0235's guard, with the round order added (marked 0236).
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
values ('0236_friend_duel_turns')
on conflict (version) do nothing;

commit;

-- Verification (read-only):
-- select version from ops.applied_migrations
--  where version = '0236_friend_duel_turns';                      -- 1 row
-- select data_type, udt_name from information_schema.columns
--  where table_schema = 'gamification' and table_name = 'friend_duels'
--    and column_name = 'turns';                                   -- ARRAY, _int2
-- select count(*) from gamification.friend_duels
--  where status in ('running', 'final', 'finished') and turns is null;
--                                                                 -- 0 before use
