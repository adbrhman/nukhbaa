-- ============================================================
-- Nukhba — Seed: Qatar Stars League (دوري نجوم قطر) — season 2026/27
-- NOT a migration: production data, applied by hand like the other seeds.
--
-- Adds the league row, the twelve clubs, and their Highlightly
-- identities, so the Qatari rule in
-- apps/server/lib/provider_sync/phase_one_rules.dart (script 408,
-- Highlightly league id 260339, season 2026) stops reporting
-- `league not in catalog` / `unmapped team`.
--
-- Team ids are the provider's own Highlightly ids for the Stars League
-- (league 260339, season 2026), read 2026-12-03 by probe 402h. The probe
-- counted the league row itself as a club (13 entries); 260339 is NOT a
-- club and is not seeded. Not verified by the probe: that season=2026 is
-- the 2026-27 season, and that the list is complete.
--
-- Three clubs already exist in the catalog from migration 0103 (AFC
-- Champions League Elite): السد، الغرافة، الشمال. They are reused by exact
-- Arabic name, never duplicated, and a club whose league is only a
-- continental tag is moved to its domestic league (migration 0038: a
-- continental tag is not a club list); another domestic league is never
-- overwritten. Names are chosen not to collide with other catalog clubs:
-- the Doha club is الأهلي القطري (the catalog already has الأهلي, Saudi,
-- and الأهلي المصري) and Qatar SC is نادي قطر (قطر is the national team).
-- No club of this league has a Highlightly identity yet.
--
-- crest_url stays NULL, as for every other seeded league: the card falls
-- back to the name (migration 0027's contract); the owner uploads crests
-- from the admin panel.
--
-- Additive and idempotent (run it twice: the second run changes nothing).
-- Expected result, counted before and after:
--   select count(*) from football_data.external_identity_map
--    where external_source = 'highlightly'
--      and canonical_table = 'team';   -- +12
-- ============================================================

begin;

insert into football_data.leagues (name, short_name, is_continental)
select 'دوري نجوم قطر', 'QSL', false
where not exists (
  select 1
  from football_data.leagues l
  where btrim(l.name) = 'دوري نجوم قطر'
);

do $$
declare
  r record;
  v_league_id uuid;
  v_team_id uuid;
  teams jsonb := '[
    {"hl":"2464429","ar":"السد","tla":"SAD"},
    {"hl":"2472088","ar":"الدحيل","tla":"DUH"},
    {"hl":"2471237","ar":"الغرافة","tla":"GHA"},
    {"hl":"2466131","ar":"الريان","tla":"RAY"},
    {"hl":"2468684","ar":"الوكرة","tla":"WAK"},
    {"hl":"2472939","ar":"العربي","tla":"ARB"},
    {"hl":"2465280","ar":"الأهلي القطري","tla":"AHQ"},
    {"hl":"2466982","ar":"السيلية","tla":"SAI"},
    {"hl":"2462727","ar":"الشحانية","tla":"SHN"},
    {"hl":"2482300","ar":"الشمال","tla":"SHM"},
    {"hl":"6406261","ar":"لوسيل","tla":"LUS"},
    {"hl":"2474641","ar":"نادي قطر","tla":"QSC"}
  ]'::jsonb;
begin
  select id into v_league_id
  from football_data.leagues
  where btrim(name) = 'دوري نجوم قطر';

  if v_league_id is null then
    raise exception 'league row missing after insert';
  end if;

  for r in select value as obj from jsonb_array_elements(teams) loop
    v_team_id := null;

    -- Already mapped from a previous run of this seed (or another seed).
    select canonical_id into v_team_id
    from football_data.external_identity_map
    where external_source = 'highlightly'
      and external_id = r.obj->>'hl'
      and canonical_table = 'team';

    -- Otherwise reuse the catalog team of the same Arabic name, so a club
    -- seeded for a continental competition is not duplicated.
    if v_team_id is null then
      select id into v_team_id
      from football_data.teams
      where btrim(name) = r.obj->>'ar'
      order by created_at
      limit 1;
    end if;

    if v_team_id is null then
      v_team_id := gen_random_uuid();
      insert into football_data.teams (id, name, short_name, crest_url, league_id)
      values (v_team_id, r.obj->>'ar', r.obj->>'tla', null, v_league_id);
    else
      -- A club belongs to its domestic league; a continental tag is not a
      -- club list (migration 0038). Never overwrite another domestic league.
      update football_data.teams t
      set league_id = v_league_id
      where t.id = v_team_id
        and (
          t.league_id is null
          or exists (
            select 1
            from football_data.leagues l
            where l.id = t.league_id
              and l.is_continental
          )
        );
    end if;

    insert into football_data.external_identity_map
      (external_source, external_id, canonical_table, canonical_id)
    values ('highlightly', r.obj->>'hl', 'team', v_team_id)
    on conflict (external_source, external_id, canonical_table) do nothing;
  end loop;
end
$$;

commit;

-- Verification (expect 12 rows, 12 distinct highlightly ids):
-- select t.name, t.short_name, m.external_id
--   from football_data.teams t
--   join football_data.leagues l on l.id = t.league_id
--   join football_data.external_identity_map m
--     on m.canonical_id = t.id
--    and m.external_source = 'highlightly'
--    and m.canonical_table = 'team'
--  where btrim(l.name) = 'دوري نجوم قطر'
--  order by t.name;
-- Duplicates check (expect 0 rows):
-- select name, count(*) from football_data.teams
--  where btrim(name) in ('السد','الغرافة','الشمال','الأهلي القطري','نادي قطر')
--  group by name having count(*) > 1;
