-- ============================================================
-- Nukhba — Seed: Copa del Rey (كأس ملك إسبانيا) — season 2026/27
-- NOT a migration: production data, applied by hand like the other seeds.
--
-- Adds ONE row to football_data.leagues: a cup competition with
-- is_continental = true and no club list, exactly like the domestic cups
-- of migration 0045 (migration 0038's rule: a competition that draws its
-- entrants from other leagues does not own clubs, so no football_data.teams
-- row is created or changed). Its entrants are the La Liga clubs already in
-- the catalog. Like 0045, short_name and logo_url stay NULL: the card falls
-- back to the name (migration 0027's contract).
--
-- The Highlightly rule for this cup (script 408, Highlightly league id
-- 122477, season 2026, read 2026-12-03 by probe 402h) matches fixtures by
-- club identity, so it needs every La Liga club to have a `highlightly`
-- identity. The last statement of this file is read-only: it checks the
-- twenty La Liga ids the probe read (league 119924, season 2026) against
-- football_data.external_identity_map. The ids are not names: the identity
-- map file has no names, so the check goes through the club row.
--   probe_ids  expect 20
--   mapped     expect 20  (a `highlightly` identity exists)
--   in_laliga  expect 20  (the club's league is الدوري الإسباني; fewer is
--                          harmless for this rule, which matches by id)
--   missing    expect empty: the Highlightly ids with no mapped club
--
-- Additive and idempotent (run it twice: the second run changes nothing).
-- ============================================================

begin;

insert into football_data.leagues (name, is_continental)
select 'كأس ملك إسبانيا', true
where not exists (
  select 1
  from football_data.leagues l
  where btrim(l.name) = 'كأس ملك إسبانيا'
);

commit;

-- Verification 1 (expect 1 row, is_continental = true):
-- select name, is_continental from football_data.leagues
--  where btrim(name) = 'كأس ملك إسبانيا';

-- Verification 2 (read-only, runs with the file): La Liga identities.
with probe (hl) as (
  values
    ('462026'),
    ('452665'),
    ('451814'),
    ('450963'),
    ('458622'),
    ('463728'),
    ('679031'),
    ('460324'),
    ('465430'),
    ('459473'),
    ('456069'),
    ('619461'),
    ('3970699'),
    ('620312'),
    ('462877'),
    ('461175'),
    ('467132'),
    ('456920'),
    ('453516'),
    ('454367')
)
select count(*)               as probe_ids,
       count(m.canonical_id)  as mapped,
       count(l.id)            as in_laliga,
       coalesce(string_agg(p.hl, ',' order by p.hl)
                filter (where m.canonical_id is null), '') as missing
from probe p
left join football_data.external_identity_map m
  on m.external_source = 'highlightly'
 and m.canonical_table = 'team'
 and m.external_id = p.hl
left join football_data.teams t on t.id = m.canonical_id
left join football_data.leagues l
  on l.id = t.league_id
 and btrim(l.name) = 'الدوري الإسباني';
