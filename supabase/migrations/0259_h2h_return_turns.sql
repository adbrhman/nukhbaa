-- ============================================================================
-- Migration 0259: a second secret order for the return rounds of a group of 12
--
-- ADDITIVE ONLY. No table is added and no row is removed. An order already
-- written for a group of 12 (January 2027 on) is lengthened; its first 11
-- turns stay as they are.
--
-- Why: a group of 12 has 11 turns and plays 19 rounds. 0184's order starts
-- again after its end, so round 12 met the opponent of round 1, round 13 that
-- of round 2, and so on: from round 12 every player knew his opponent ahead.
--
-- From now the order of such a group has 19 turns: the 11 of 0184, then 8
-- different turns drawn again by gen_random_uuid(), the first of them never
-- the 11th (no opponent twice running). Every player still meets eight
-- opponents twice and three once. No Dart change: H2hLeaguePolicy.turnOf
-- reads turns[round] from a list of any length.
--
-- Groups of other sizes and months before January 2027 are untouched.
-- Safe to re-run.
-- ============================================================================

begin;

create or replace function gamification.draw_h2h_return_turns(
  p_last  integer,
  p_turns integer,
  p_count integer
)
returns smallint[]
language plpgsql
volatile
set search_path = ''
as $$
declare
  v_return smallint[];
begin
  loop
    v_return := array(
      select g::smallint
        from generate_series(1, p_turns) as g
       order by gen_random_uuid()
       limit p_count
    );
    exit when v_return[1] <> p_last;
  end loop;
  return v_return;
end;
$$;

revoke all on function gamification.draw_h2h_return_turns(integer, integer, integer)
  from public, anon, authenticated;

create or replace function gamification.check_h2h_league_turns()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_capacity smallint;
  v_month    date;
  v_turns    integer;
  v_return   integer := 0;
  v_given    integer;
begin
  select l.capacity, l.month_start
    into v_capacity, v_month
    from gamification.h2h_leagues l
   where l.id = new.league_id;
  if v_capacity is null then
    -- The foreign key reports the missing group.
    return new;
  end if;

  v_turns := v_capacity - 1;
  if v_capacity = 12 and v_month >= date '2027-01-01' then
    v_return := 19 - v_turns;
  end if;
  v_given := coalesce(cardinality(new.turns), 0);

  if v_given not in (v_turns, v_turns + v_return)
     or (select count(distinct t)
           from unnest(new.turns[1:v_turns]) as t
          where t between 1 and v_turns) <> v_turns then
    raise exception
      'h2h turns of group % must order 1..% once each', new.league_id, v_turns
      using errcode = 'check_violation',
            constraint = 'h2h_league_turns_order';
  end if;

  if v_return > 0 then
    if v_given = v_turns then
      new.turns := new.turns || gamification.draw_h2h_return_turns(
        new.turns[v_turns], v_turns, v_return);
    elsif (select count(distinct t)
             from unnest(new.turns[v_turns + 1:v_given]) as t
            where t between 1 and v_turns) <> v_return
          or new.turns[v_turns + 1] = new.turns[v_turns] then
      -- An order restored whole (a backup) keeps its own return turns.
      raise exception
        'h2h return turns of group % are not valid', new.league_id
        using errcode = 'check_violation',
              constraint = 'h2h_league_turns_order';
    end if;
  end if;

  if exists (
    select 1
      from gamification.h2h_league_members m
      join gamification.h2h_rounds r on r.month_start = v_month
      join gamification.h2h_round_locks k on k.round_id = r.id
     where m.league_id = new.league_id
       and m.joined_at <= k.locked_at
  ) then
    raise exception
      'h2h group % already played a round in the old order', new.league_id
      using errcode = 'check_violation',
            constraint = 'h2h_league_turns_played';
  end if;
  return new;
end;
$$;

comment on function gamification.check_h2h_league_turns() is
  'h2h_league_turns: a permutation of 1 .. capacity - 1, refused once a '
  'member of the group was seated before a round of its month locked '
  '(0184). A group of 12 from January 2027 gets 8 return turns too (0259).';

comment on table gamification.h2h_league_turns is
  'The secret order in which a head-to-head group plays the turns of its '
  'round-robin (0184): round n plays turn turns[n]. A permutation of '
  '1 .. capacity - 1, then, for a group of 12 from January 2027, 8 return '
  'turns (0259). Server-only; never sent to a client.';

-- Orders already written, if the draw ran before this migration. A month
-- whose round 12 is locked is left as it was played.
alter table gamification.h2h_league_turns
  disable trigger h2h_league_turns_reject_mutation;

update gamification.h2h_league_turns t
   set turns = t.turns
             || gamification.draw_h2h_return_turns(t.turns[11], 11, 8)
  from gamification.h2h_leagues l
 where l.id = t.league_id
   and l.capacity = 12
   and l.month_start >= date '2027-01-01'
   and cardinality(t.turns) = 11
   and (select count(*)
          from gamification.h2h_rounds r
          join gamification.h2h_round_locks k on k.round_id = r.id
         where r.month_start = l.month_start) <= 11;

alter table gamification.h2h_league_turns
  enable trigger h2h_league_turns_reject_mutation;

insert into ops.applied_migrations (version)
values ('0259_h2h_return_turns')
on conflict (version) do nothing;

commit;

-- Verification (read-only):
-- select version from ops.applied_migrations
--  where version = '0259_h2h_return_turns';                        -- 1 row
-- select cardinality(t.turns), count(*)
--   from gamification.h2h_league_turns t
--   join gamification.h2h_leagues l on l.id = t.league_id
--  where l.month_start = date '2027-01-01'
--  group by 1;          -- 19 for every group of 12 (no row before the draw)
