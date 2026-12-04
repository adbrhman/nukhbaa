-- ============================================================================
-- Migration 0231: the week (script 413)
--
-- ADDITIVE ONLY. Three new tables, one function, and one check constraint
-- widened by one value; no existing row is changed or removed. The old
-- weekly league (0061, gamification.weekly_leagues) is not touched.
--
-- The week is not a second season. Its board is derived from the month's own
-- points, by the kickoff time of each match in Riyadh time, from Monday
-- 00:00 to the next Monday 00:00; a week may cross two months. A week is
-- named by its Monday (week_start, a date in Riyadh time).
--
-- Tables
--   competition.week_champions      the crowned champion of a week
--   competition.week_podium         its second and third places
--   competition.week_crown_notices  what the owner was told, once
--
-- Function (server only; read only)
--   competition.week_played(week, user)  did the user predict a shown,
--                                        non-test match of that week
--
-- ## Archived replacement (new on this pattern)
-- month_champions (0077) is never edited and a wrong champion is never
-- replaced. A week's champion can be replaced by an owner, so the old row
-- stays as it was and is archived, never deleted:
--   * a crowning is born active; at most ONE active crowning per week (a
--     partial unique index, backed by a guard that says why);
--   * replacing = (1) set superseded_at and superseded_by on the active row,
--     (2) insert the new row with source 'owner' and its reason, in that
--     order and in one transaction (done by the server);
--   * a superseded row is final: nothing in it changes afterwards, not even
--     its picture;
--   * on an active row only the picture may change;
--   * source 'auto' is the server crowning as the owner seat (crowned_by is
--     the owner's user, as in AutoCrownMonths) and carries no reason;
--     source 'owner' is a hand crowning or a replacement and carries a
--     mandatory reason (1 to 500 characters);
--   * the same rule serves the podium rows (their own superseded columns).
--
-- No prize: there is no prize column (decided 2026-11-09).
--
-- Every owner step under /owner is already appended to admin.owner_audit_log
-- (0219) by the server; this migration adds no log of its own.
--
-- Server-only, like 0077. Apply BEFORE deploying the server. Safe to re-run.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- The champion of a week.
-- ---------------------------------------------------------------------------
create table if not exists competition.week_champions (
  id               bigint      generated always as identity primary key,
  week_start       date        not null,
  user_id          uuid        not null
    constraint week_champions_user_fkey
      references identity.users (id) on delete restrict,
  points           integer     not null,
  exact_count      integer     not null,
  decided_count    integer     not null,
  source           text        not null,
  reason           text,
  crowned_at       timestamptz not null default now(),
  crowned_by       uuid        not null
    constraint week_champions_crowned_by_fkey
      references identity.users (id) on delete restrict,
  superseded_at    timestamptz,
  superseded_by    uuid
    constraint week_champions_superseded_by_fkey
      references identity.users (id) on delete restrict,
  photo_bytes      bytea,
  photo_mime       text,
  photo_updated_at timestamptz,
  constraint week_champions_monday
    check (extract(isodow from week_start) = 1),
  constraint week_champions_counts_check
    check (points >= 0 and exact_count >= 0 and decided_count >= exact_count),
  constraint week_champions_source_check
    check (source in ('auto', 'owner')),
  constraint week_champions_reason_check
    check (
      (source = 'auto' and reason is null)
      or (source = 'owner'
          and reason is not null
          and char_length(btrim(reason)) between 1 and 500)
    ),
  constraint week_champions_superseded_check
    check (
      (superseded_at is null and superseded_by is null)
      or (superseded_at is not null
          and superseded_by is not null
          and superseded_at >= crowned_at)
    ),
  constraint week_champions_photo_consistent
    check (
      (photo_bytes is null
        and photo_mime is null
        and photo_updated_at is null)
      or (photo_bytes is not null
        and photo_mime is not null
        and photo_mime in ('image/jpeg', 'image/png', 'image/webp')
        and photo_updated_at is not null
        and octet_length(photo_bytes) between 1 and 524288)
    )
);

comment on table competition.week_champions is
  'The crowned champion of a week (0231), named by its Monday in Riyadh '
  'time. At most one ACTIVE row per week (superseded_at is null); an owner '
  'replaces a crowning by superseding the old row, which stays archived, '
  'never deleted. Server-only.';

create unique index if not exists week_champions_one_active_idx
  on competition.week_champions (week_start)
  where superseded_at is null;

create index if not exists week_champions_week_idx
  on competition.week_champions (week_start desc, id desc);

-- ---------------------------------------------------------------------------
-- The second and third places of a week. Same archive rule as above.
-- ---------------------------------------------------------------------------
create table if not exists competition.week_podium (
  id               bigint      generated always as identity primary key,
  week_start       date        not null,
  place            smallint    not null,
  user_id          uuid        not null
    constraint week_podium_user_fkey
      references identity.users (id) on delete restrict,
  points           integer     not null,
  exact_count      integer     not null,
  decided_count    integer     not null,
  set_at           timestamptz not null default now(),
  set_by           uuid        not null
    constraint week_podium_set_by_fkey
      references identity.users (id) on delete restrict,
  superseded_at    timestamptz,
  superseded_by    uuid
    constraint week_podium_superseded_by_fkey
      references identity.users (id) on delete restrict,
  photo_bytes      bytea,
  photo_mime       text,
  photo_updated_at timestamptz,
  constraint week_podium_monday
    check (extract(isodow from week_start) = 1),
  constraint week_podium_place_range
    check (place between 2 and 3),
  constraint week_podium_counts_check
    check (points >= 0 and exact_count >= 0 and decided_count >= 0),
  constraint week_podium_superseded_check
    check (
      (superseded_at is null and superseded_by is null)
      or (superseded_at is not null
          and superseded_by is not null
          and superseded_at >= set_at)
    ),
  constraint week_podium_photo_consistent
    check (
      (photo_bytes is null
        and photo_mime is null
        and photo_updated_at is null)
      or (photo_bytes is not null
        and photo_mime is not null
        and photo_mime in ('image/jpeg', 'image/png', 'image/webp')
        and photo_updated_at is not null
        and octet_length(photo_bytes) between 1 and 524288)
    )
);

comment on table competition.week_podium is
  'The second and third places of a crowned week (0231). One active row '
  'per place and per player (superseded_at is null); a superseded row is '
  'archived, never deleted. Server-only.';

create unique index if not exists week_podium_place_active_idx
  on competition.week_podium (week_start, place)
  where superseded_at is null;

create unique index if not exists week_podium_user_active_idx
  on competition.week_podium (week_start, user_id)
  where superseded_at is null;

-- ---------------------------------------------------------------------------
-- What the owner was told about a week, so a check every two minutes tells
-- him each thing once. The kinds are those of month_crown_notices after
-- 0218: the crowning, a tie that the oldest account cannot settle, a week
-- crowned before a later result changed its first three, an empty week, and
-- a week held because the week_crowning switch is off.
-- ---------------------------------------------------------------------------
create table if not exists competition.week_crown_notices (
  week_start date        not null,
  kind       text        not null,
  signature  text        not null,
  sent_at    timestamptz not null default now(),
  constraint week_crown_notices_pkey primary key (week_start, kind, signature),
  constraint week_crown_notices_monday
    check (extract(isodow from week_start) = 1),
  constraint week_crown_notices_kind_check
    check (kind in ('crowned', 'tie', 'changed', 'empty', 'held')),
  constraint week_crown_notices_signature_check
    check (char_length(signature) between 1 and 400)
);

comment on table competition.week_crown_notices is
  'One row per thing the owner was told about a week''s automatic crowning '
  '(0231): written once, never changed.';

-- ---------------------------------------------------------------------------
-- Did [p_user] predict a shown, non-test match whose kickoff falls in the
-- week that starts on [p_week] (Monday 00:00 to the next Monday 00:00,
-- Riyadh time)?
-- ---------------------------------------------------------------------------
create or replace function competition.week_played(
  p_week date,
  p_user uuid
) returns boolean
language sql
stable
set search_path = ''
as $$
  select exists (
    select 1
      from competition.fixture_schedules fs
      join competition.season_fixtures sf on sf.fixture_id = fs.fixture_id
      join competition.participants p on p.season_id = sf.season_id
      join prediction.fixture_predictions fp
        on fp.fixture_id = fs.fixture_id
       and fp.participant_id = p.id
     where p.user_id = p_user
       and fs.hidden_at is null
       and not fs.is_test
       and fs.kickoff_at >= (p_week::timestamp at time zone 'Asia/Riyadh')
       and fs.kickoff_at < ((p_week + 7)::timestamp at time zone 'Asia/Riyadh')
  )
$$;

-- ---------------------------------------------------------------------------
-- Guards: the backstop for rules the server already enforces.
-- ---------------------------------------------------------------------------
create or replace function competition.week_champions_guard_insert()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.superseded_at is not null then
    raise exception 'week_champions: a new crowning is never born superseded'
      using errcode = 'check_violation',
            constraint = 'week_champions_born_active';
  end if;
  if new.week_start > (now() at time zone 'Asia/Riyadh')::date then
    raise exception 'week_champions: the week has not started'
      using errcode = 'check_violation',
            constraint = 'week_champions_started';
  end if;
  if not competition.week_played(new.week_start, new.user_id) then
    raise exception 'week_champions: the champion did not play this week'
      using errcode = 'check_violation',
            constraint = 'week_champions_played';
  end if;
  if exists (
    select 1 from competition.week_champions c
    where c.week_start = new.week_start and c.superseded_at is null
  ) then
    raise exception
      'week_champions: this week already has a champion, supersede it first'
      using errcode = 'check_violation',
            constraint = 'week_champions_one_active';
  end if;
  if exists (
    select 1 from competition.week_podium p
    where p.week_start = new.week_start
      and p.user_id = new.user_id
      and p.superseded_at is null
  ) then
    raise exception
      'week_champions: the player is on the week podium, supersede that place first'
      using errcode = 'check_violation',
            constraint = 'week_champions_not_on_podium';
  end if;
  return new;
end
$$;

create or replace function competition.week_champions_guard_change()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'week_champions: a crowning is never deleted'
      using errcode = 'check_violation';
  end if;
  if old.superseded_at is not null then
    raise exception 'week_champions: a superseded crowning is final'
      using errcode = 'check_violation';
  end if;
  if (new.id, new.week_start, new.user_id, new.points, new.exact_count,
      new.decided_count, new.source, new.reason, new.crowned_at,
      new.crowned_by)
     is distinct from
     (old.id, old.week_start, old.user_id, old.points, old.exact_count,
      old.decided_count, old.source, old.reason, old.crowned_at,
      old.crowned_by) then
    raise exception
      'week_champions: only the picture may change, or the crowning is superseded'
      using errcode = 'check_violation';
  end if;
  return new;
end
$$;

create or replace function competition.week_podium_guard_insert()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.superseded_at is not null then
    raise exception 'week_podium: a new place is never born superseded'
      using errcode = 'check_violation',
            constraint = 'week_podium_born_active';
  end if;
  if not exists (
    select 1 from competition.week_champions c
    where c.week_start = new.week_start and c.superseded_at is null
  ) then
    raise exception 'week_podium: the week is not crowned'
      using errcode = 'check_violation',
            constraint = 'week_podium_after_crowning';
  end if;
  if exists (
    select 1 from competition.week_champions c
    where c.week_start = new.week_start
      and c.user_id = new.user_id
      and c.superseded_at is null
  ) then
    raise exception 'week_podium: a champion is not on the podium'
      using errcode = 'check_violation',
            constraint = 'week_podium_not_champion';
  end if;
  if not competition.week_played(new.week_start, new.user_id) then
    raise exception 'week_podium: the player did not play this week'
      using errcode = 'check_violation',
            constraint = 'week_podium_played';
  end if;
  return new;
end
$$;

create or replace function competition.week_podium_guard_change()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'week_podium: a place is never deleted'
      using errcode = 'check_violation';
  end if;
  if old.superseded_at is not null then
    raise exception 'week_podium: a superseded place is final'
      using errcode = 'check_violation';
  end if;
  if (new.id, new.week_start, new.place, new.user_id, new.points,
      new.exact_count, new.decided_count, new.set_at, new.set_by)
     is distinct from
     (old.id, old.week_start, old.place, old.user_id, old.points,
      old.exact_count, old.decided_count, old.set_at, old.set_by) then
    raise exception
      'week_podium: only the picture may change, or the place is superseded'
      using errcode = 'check_violation';
  end if;
  return new;
end
$$;

drop trigger if exists week_champions_guard_insert
  on competition.week_champions;
create trigger week_champions_guard_insert
  before insert on competition.week_champions
  for each row execute function competition.week_champions_guard_insert();

drop trigger if exists week_champions_guard_change
  on competition.week_champions;
create trigger week_champions_guard_change
  before update or delete on competition.week_champions
  for each row execute function competition.week_champions_guard_change();

drop trigger if exists week_podium_guard_insert on competition.week_podium;
create trigger week_podium_guard_insert
  before insert on competition.week_podium
  for each row execute function competition.week_podium_guard_insert();

drop trigger if exists week_podium_guard_change on competition.week_podium;
create trigger week_podium_guard_change
  before update or delete on competition.week_podium
  for each row execute function competition.week_podium_guard_change();

-- ---------------------------------------------------------------------------
-- Server-only.
-- ---------------------------------------------------------------------------
alter table competition.week_champions enable row level security;
alter table competition.week_podium enable row level security;
alter table competition.week_crown_notices enable row level security;
revoke all on competition.week_champions from anon, authenticated;
revoke all on competition.week_podium from anon, authenticated;
revoke all on competition.week_crown_notices from anon, authenticated;
revoke all on function competition.week_played(date, uuid)
  from public, anon, authenticated;
revoke all on function competition.week_champions_guard_insert()
  from public, anon, authenticated;
revoke all on function competition.week_champions_guard_change()
  from public, anon, authenticated;
revoke all on function competition.week_podium_guard_insert()
  from public, anon, authenticated;
revoke all on function competition.week_podium_guard_change()
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- The owner's switch for the week's crowning: on by default, as the others.
-- The constraint is widened from its latest shape (0225); every earlier key
-- stays. While it is off the week is held (kind 'held'); an owner may still
-- crown by hand.
-- ---------------------------------------------------------------------------
alter table ops.owner_switches
  drop constraint if exists owner_switches_key_check;
alter table ops.owner_switches
  add constraint owner_switches_key_check
  check (switch_key in (
    'crowning', 'predictions', 'chat',
    'h2h_rounds', 'h2h_cup', 'h2h_cup_crowning',
    'week_crowning'
  ));

insert into ops.owner_switches (switch_key, is_on)
values ('week_crowning', true)
on conflict (switch_key) do nothing;

insert into ops.applied_migrations (version)
values ('0231_week_contest')
on conflict (version) do nothing;

commit;

-- Verification (read-only):
-- select version from ops.applied_migrations
--  where version = '0231_week_contest';                            -- 1 row
-- select switch_key, is_on from ops.owner_switches order by switch_key;
--   chat, crowning, h2h_cup, h2h_cup_crowning, h2h_rounds, predictions,
--   week_crowning (true)
-- select relname, relrowsecurity from pg_class
--  where oid in ('competition.week_champions'::regclass,
--                'competition.week_podium'::regclass,
--                'competition.week_crown_notices'::regclass);       -- all true
