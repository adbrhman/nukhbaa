-- ============================================================
-- Nukhba — Seed: Campeonato Brasileiro Série A (الدوري البرازيلي) — season 2026
-- NOT a migration: production data, applied by hand like the other seeds.
--
-- Adds the league row, the twenty clubs, and their football-data.org
-- identities, so `BSA` in apps/server/lib/provider_sync/phase_one_rules.dart
-- (script 408) stops reporting `league not in catalog` / `unmapped team`.
--
-- Team ids are the provider's own /v4/competitions/BSA/teams list, season
-- id 2474 (2026-01-28 -> 2026-12-02), read 2026-12-03 by probe 402f. That
-- season has ended (all 380 matches FINISHED) and the 2027 list was not
-- published yet (teams?season=2027 -> 404). So this is the 2026 list: after
-- promotion and relegation a later additive seed adds the changes. Until
-- the provider publishes season 2027 the `BSA` rule returns no upcoming
-- matches. Owner decision 2026-12-03: seed the twenty now, file named 2026.
--
-- Four clubs already exist in the catalog from 0050 (Club World Cup) and
-- 0104 (derbies): بوتافوغو، فلامنغو، فلومينينسي، بالميراس. They are reused by
-- exact Arabic name, never duplicated. Match clubs by the numeric id, not by
-- the provider's tla: it is not unique (COR is both Coritiba and
-- Corinthians).
--
-- crest_url stays NULL, as for every other seeded league: the card falls
-- back to the name (migration 0027's contract); the owner uploads crests
-- from the admin panel.
--
-- Additive and idempotent (run it twice: the second run changes nothing).
-- Expected result, counted before and after:
--   select count(*) from football_data.external_identity_map
--    where external_source = 'football-data'
--      and canonical_table = 'team';   -- +20 (130 -> 150 if 403 applied)
-- ============================================================

begin;

insert into football_data.leagues (name, short_name, is_continental)
select 'الدوري البرازيلي', 'BSA', false
where not exists (
  select 1
  from football_data.leagues l
  where btrim(l.name) = 'الدوري البرازيلي'
);

do $$
declare
  r record;
  v_league_id uuid;
  v_team_id uuid;
  teams jsonb := '[
    {"fd":"1770","ar":"بوتافوغو","tla":"BOT"},
    {"fd":"1783","ar":"فلامنغو","tla":"FLA"},
    {"fd":"1765","ar":"فلومينينسي","tla":"FLU"},
    {"fd":"1769","ar":"بالميراس","tla":"PAL"},
    {"fd":"1766","ar":"أتلتيكو مينيرو","tla":"CAM"},
    {"fd":"1768","ar":"أتلتيكو باراناينسي","tla":"CAP"},
    {"fd":"1780","ar":"فاسكو دا غاما","tla":"VAS"},
    {"fd":"1772","ar":"شابيكوينسي","tla":"CHA"},
    {"fd":"4287","ar":"ريمو","tla":"CRE"},
    {"fd":"4241","ar":"كوريتيبا","tla":"COR"},
    {"fd":"1771","ar":"كروزيرو","tla":"CRU"},
    {"fd":"1777","ar":"باهيا","tla":"BAH"},
    {"fd":"1782","ar":"فيتوريا","tla":"VIT"},
    {"fd":"1767","ar":"غريميو","tla":"FBP"},
    {"fd":"4364","ar":"ميراسول","tla":"MIR"},
    {"fd":"4286","ar":"ريد بول براغانتينو","tla":"RBB"},
    {"fd":"1779","ar":"كورينثيانز","tla":"COR"},
    {"fd":"6684","ar":"إنترناسيونال","tla":"SCI"},
    {"fd":"6685","ar":"سانتوس","tla":"SAN"},
    {"fd":"1776","ar":"ساو باولو","tla":"PAU"}
  ]'::jsonb;
begin
  select id into v_league_id
  from football_data.leagues
  where btrim(name) = 'الدوري البرازيلي';

  if v_league_id is null then
    raise exception 'league row missing after insert';
  end if;

  for r in select value as obj from jsonb_array_elements(teams) loop
    v_team_id := null;

    -- Already mapped from a previous run of this seed (or another seed).
    select canonical_id into v_team_id
    from football_data.external_identity_map
    where external_source = 'football-data'
      and external_id = r.obj->>'fd'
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
    values ('football-data', r.obj->>'fd', 'team', v_team_id)
    on conflict (external_source, external_id, canonical_table) do nothing;
  end loop;
end
$$;

commit;

-- Verification (expect 20 rows, 20 distinct football-data ids):
-- select t.name, t.short_name, m.external_id
--   from football_data.teams t
--   join football_data.leagues l on l.id = t.league_id
--   join football_data.external_identity_map m
--     on m.canonical_id = t.id
--    and m.external_source = 'football-data'
--    and m.canonical_table = 'team'
--  where btrim(l.name) = 'الدوري البرازيلي'
--  order by t.name;
-- Duplicates check (expect 0 rows):
-- select name, count(*) from football_data.teams
--  where btrim(name) in ('بوتافوغو','فلامنغو','فلومينينسي','بالميراس')
--  group by name having count(*) > 1;
