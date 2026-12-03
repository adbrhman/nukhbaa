-- ============================================================
-- Nukhba — Seed: Super Lig (الدوري التركي) — season 2026/27
-- NOT a migration: production data, applied by hand like the other seeds.
--
-- Adds the league row, the eighteen clubs, and their Highlightly
-- identities, so the Turkish rule in
-- apps/server/lib/provider_sync/phase_one_rules.dart (script 408,
-- Highlightly league id 173537, season 2026) stops reporting
-- `league not in catalog` / `unmapped team`.
--
-- Team ids are the provider's own Highlightly ids for the Super Lig
-- (league 173537, season 2026), read 2026-12-03 by probe 402h. The probe
-- counted the league row itself as a club (19 entries); 173537 is NOT a
-- club and is not seeded. Not verified by the probe: that season=2026 is
-- the 2026-27 season, and that the list is complete.
--
-- Three clubs already exist in the catalog: Galatasaray (549679, in
-- highlightly_team_map_2026_27.sql among the existing clubs), Fenerbahce
-- (520745) and Besiktas (467983) (both created by the same file for the
-- European competitions, under the Arabic names فنربخشة and بشكتاش).
-- Each club is resolved by its Highlightly id first, then by exact Arabic
-- name, and only then created, so none of them is duplicated. The probe's
-- note that Galatasaray was the only mapped club read just the 121
-- existing ids of that file, not the 20 clubs it creates.
-- Like PSV and Ajax in the Eredivisie seed, a club whose league is only a
-- continental tag is moved to its domestic league (migration 0038: a
-- continental tag is not a club list); another domestic league is never
-- overwritten.
--
-- crest_url stays NULL, as for every other seeded league: the card falls
-- back to the name (migration 0027's contract); the owner uploads crests
-- from the admin panel.
--
-- Additive and idempotent (run it twice: the second run changes nothing).
-- Expected result, counted before and after:
--   select count(*) from football_data.external_identity_map
--    where external_source = 'highlightly'
--      and canonical_table = 'team';   -- +15 (141 -> 156 if the
--                                      --  Highlightly map is applied)
-- ============================================================

begin;

insert into football_data.leagues (name, short_name, is_continental)
select 'الدوري التركي', 'TSL', false
where not exists (
  select 1
  from football_data.leagues l
  where btrim(l.name) = 'الدوري التركي'
);

do $$
declare
  r record;
  v_league_id uuid;
  v_team_id uuid;
  teams jsonb := '[
    {"hl":"549679","ar":"غلطة سراي","tla":"GAL"},
    {"hl":"520745","ar":"فنربخشة","tla":"FEN"},
    {"hl":"467983","ar":"بشكتاش","tla":"BES"},
    {"hl":"850082","ar":"طرابزون سبور","tla":"TRA"},
    {"hl":"480748","ar":"إسطنبول باشاك شهير","tla":"IBB"},
    {"hl":"846678","ar":"غوزتيبي","tla":"GOZ"},
    {"hl":"3066937","ar":"سامسون سبور","tla":"SAM"},
    {"hl":"848380","ar":"ألانيا سبور","tla":"ALA"},
    {"hl":"517341","ar":"قونية سبور","tla":"KON"},
    {"hl":"857741","ar":"ريزه سبور","tla":"RIZ"},
    {"hl":"855188","ar":"قاسم باشا","tla":"KAS"},
    {"hl":"849231","ar":"جنجلربيرليغي","tla":"GEN"},
    {"hl":"3041407","ar":"غازي عنتاب","tla":"GAZ"},
    {"hl":"3054172","ar":"أيوب سبور","tla":"EYU"},
    {"hl":"6307545","ar":"كوجالي سبور","tla":"KOC"},
    {"hl":"859443","ar":"إرزروم بي بي","tla":"ERZ"},
    {"hl":"3046513","ar":"آمد","tla":"AMD"},
    {"hl":"5398677","ar":"يني تشوروم","tla":"COR"}
  ]'::jsonb;
begin
  select id into v_league_id
  from football_data.leagues
  where btrim(name) = 'الدوري التركي';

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

-- Verification (expect 18 rows, 18 distinct highlightly ids):
-- select t.name, t.short_name, m.external_id
--   from football_data.teams t
--   join football_data.leagues l on l.id = t.league_id
--   join football_data.external_identity_map m
--     on m.canonical_id = t.id
--    and m.external_source = 'highlightly'
--    and m.canonical_table = 'team'
--  where btrim(l.name) = 'الدوري التركي'
--  order by t.name;
-- Duplicates check (expect 0 rows):
-- select name, count(*) from football_data.teams
--  where btrim(name) in ('غلطة سراي','فنربخشة','بشكتاش')
--  group by name having count(*) > 1;
