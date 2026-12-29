-- Friend duel rooms keep their own round days (owner, 2026-12-29). Until now
-- they borrowed the head-to-head league's rounds, at most 19 a month, so a
-- room approved after the 19th had none. From here every Riyadh day with 6
-- fixtures or more is a room round. Additive: the head-to-head tables are
-- only read, once, to keep the rounds the rooms already played.

begin;

-- One row: when the rooms' own days began. No day whose first kickoff is at
-- or before it becomes a round.
create table if not exists gamification.friend_duel_calendar (
  only_row   boolean     primary key default true
    constraint friend_duel_calendar_one_row check (only_row),
  started_at timestamptz not null default now()
);

create table if not exists gamification.friend_duel_days (
  day       date        primary key,
  locked_at timestamptz not null default now()
);

create table if not exists gamification.friend_duel_day_fixtures (
  day        date not null
    constraint friend_duel_day_fixtures_day_fkey
      references gamification.friend_duel_days (day),
  fixture_id uuid not null
    constraint friend_duel_day_fixtures_fixture_id_fkey
      references competition.fixture_schedules (fixture_id),
  constraint friend_duel_day_fixtures_pkey primary key (day, fixture_id)
);

create index if not exists friend_duel_day_fixtures_fixture_idx
  on gamification.friend_duel_day_fixtures (fixture_id);

comment on table gamification.friend_duel_days is
  'The round days of the friend duel rooms (0258), kept from the first '
  'kickoff of the day. Server-only.';

insert into gamification.friend_duel_calendar (only_row)
values (true)
on conflict (only_row) do nothing;

-- The locked head-to-head rounds, so that a room played on them reads the
-- same rounds, lists and points as before.
insert into gamification.friend_duel_days (day, locked_at)
select r.day, k.locked_at
  from gamification.h2h_rounds r
  join gamification.h2h_round_locks k on k.round_id = r.id
on conflict (day) do nothing;

insert into gamification.friend_duel_day_fixtures (day, fixture_id)
select r.day, f.fixture_id
  from gamification.h2h_rounds r
  join gamification.h2h_round_fixtures f on f.round_id = r.id
on conflict (day, fixture_id) do nothing;

alter table gamification.friend_duel_calendar     enable row level security;
alter table gamification.friend_duel_days         enable row level security;
alter table gamification.friend_duel_day_fixtures enable row level security;

revoke all on gamification.friend_duel_calendar from anon, authenticated;
revoke all on gamification.friend_duel_days from anon, authenticated;
revoke all on gamification.friend_duel_day_fixtures from anon, authenticated;

insert into ops.applied_migrations (version)
values ('0258_friend_duel_days')
on conflict (version) do nothing;

commit;
