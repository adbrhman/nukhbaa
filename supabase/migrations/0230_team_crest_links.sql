-- ============================================================================
-- Migration 0230: the owner uploads a team's crest from his phone (script 395)
--
-- ADDITIVE ONLY. One new table, one new column, one wider check and one new
-- index; no existing row is changed or removed (the 235 club crests of 0210,
-- the points, the history and the standings are untouched).
--
-- Decided by the owner on 2026-12-02 (plan docs/handoff/team-logo-plan.md,
-- scripts 395 to 401): the owner alone can give any team without a crest its
-- crest from his gallery. The team id is tied to its crest on the server, so
-- the app shows it by id before it falls back to the name it resolves today.
--
-- 1. media.team_crest_links: one row per team -- its Storage path
--    (`teams/<team id>.<8 hex>.png`, so a new file is a new URL and no cache
--    keeps an old one), the file's size, who uploaded it and when. A second
--    upload for the same team replaces the row (ON CONFLICT (team_id) DO
--    UPDATE in the adapter); a deleted team takes its link with it.
--    The path is tied to the row's own team id by a check, so a link can
--    never point at another team's file nor at a club crest (`clubs/`). The
--    8 hex are a pattern only (the adapter computes them, FNV-1a 32 bit):
--    no sha256 is required and no extension is needed.
-- 2. media.crest_events.team_id: the team an `uploaded` event is about
--    (optional; ON DELETE SET NULL keeps the log when a team is deleted).
-- 3. media.crest_events.action also accepts `uploaded`. An upload has no
--    club slug.
--
-- Same bucket as 0210 (`crests`: public, PNG, 256 KB at most). Server only
-- (no grant to anon or authenticated). Safe to re-run.
--
-- Apply BEFORE pushing the server. No Dart file reads this table yet.
-- ============================================================================

begin;

create table if not exists media.team_crest_links (
  team_id uuid primary key
    constraint team_crest_links_team_fkey
      references football_data.teams (id) on delete cascade,
  object_path text not null unique,
  byte_size integer not null
    constraint team_crest_links_size_check
      check (byte_size between 1 and 262144),
  uploaded_at timestamptz not null default now(),
  uploaded_by uuid
    constraint team_crest_links_uploader_fkey
      references identity.users (id) on delete set null,
  constraint team_crest_links_path_check
    check (object_path ~ ('^teams/' || team_id::text || '\.[0-9a-f]{8}\.png$'))
);

comment on table media.team_crest_links is
  'A team''s crest, uploaded by the owner (0230): one row per team, its '
  'Storage path in the public bucket crests (teams/<team id>.<8 hex>.png), '
  'its size, who and when. Replaced by the next upload. Server-only.';

alter table media.crest_events
  add column if not exists team_id uuid
    constraint crest_events_team_fkey
      references football_data.teams (id) on delete set null;

alter table media.crest_events
  drop constraint if exists crest_events_action_check;
alter table media.crest_events
  add constraint crest_events_action_check
    check (action in
      ('hidden', 'shown', 'deleted', 'clubs_on', 'clubs_off', 'uploaded'));

alter table media.crest_events
  drop constraint if exists crest_events_uploaded_slug_check;
alter table media.crest_events
  add constraint crest_events_uploaded_slug_check
    check (action <> 'uploaded' or slug is null);

create index if not exists crest_events_team_idx
  on media.crest_events (team_id, at desc)
  where team_id is not null;

alter table media.team_crest_links enable row level security;
revoke all on media.team_crest_links from anon, authenticated;

insert into ops.applied_migrations (version)
values ('0230_team_crest_links')
on conflict (version) do nothing;

commit;

-- Verification (read-only):
-- select version from ops.applied_migrations
--  where version = '0230_team_crest_links';                          -- 1 row
-- select relrowsecurity from pg_class
--  where oid = 'media.team_crest_links'::regclass;                    -- true
-- select pg_get_constraintdef(oid) from pg_constraint
--  where conname = 'crest_events_action_check';                       -- six values
