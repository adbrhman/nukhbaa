-- ============================================================
-- Nukhba — Seed: Eredivisie (الدوري الهولندي) — season 2026/27
-- NOT a migration: production data, applied by hand like the other seeds.
--
-- Adds the league row, the eighteen clubs, and their football-data.org
-- identities, so `DED` in apps/server/lib/provider_sync/phase_one_rules.dart
-- (script 408) stops reporting `league not in catalog` / `unmapped team`.
--
-- Team ids are the provider's own /v4/competitions/DED/teams list, season
-- id 2493 (2026-08-07 -> 2027-05-23), read 2026-12-03 by probe 402f.
-- Five clubs may already exist in the catalog from ucl_2026_27.sql,
-- europa_2026_27.sql, 0104 and 0181 (PSV، فينورد، أياكس، تفينتي، نايميخن)
-- and are reused by exact Arabic name, never duplicated. PSV (674) and
-- Feyenoord (675) already have a football-data identity from
-- football_data_team_map_2026_27.sql; the identity insert skips them.
--
-- crest_url stays NULL, as for every other seeded league: the card falls
-- back to the name (migration 0027's contract); the owner uploads crests
-- from the admin panel.
--
-- Additive and idempotent (run it twice: the second run changes nothing).
-- Expected result, counted before and after:
--   select count(*) from football_data.external_identity_map
--    where external_source = 'football-data'
--      and canonical_table = 'team';   -- +16 (114 -> 130 if Ligue 1 applied)
-- ============================================================

begin;

insert into football_data.leagues (name, short_name, is_continental)
select 'الدوري الهولندي', 'DED', false
where not exists (
  select 1
  from football_data.leagues l
  where btrim(l.name) = 'الدوري الهولندي'
);

do $$
declare
  r record;
  v_league_id uuid;
  v_team_id uuid;
  teams jsonb := '[
    {"fd":"674","ar":"أيندهوفن","tla":"PSV"},
    {"fd":"675","ar":"فينورد","tla":"FEY"},
    {"fd":"678","ar":"أياكس","tla":"AJA"},
    {"fd":"666","ar":"تفينتي","tla":"TWE"},
    {"fd":"1915","ar":"نايميخن","tla":"NEC"},
    {"fd":"682","ar":"أيه زد ألكمار","tla":"AZ"},
    {"fd":"676","ar":"أوترخت","tla":"UTR"},
    {"fd":"677","ar":"خرونينجن","tla":"GRO"},
    {"fd":"673","ar":"هيرنفين","tla":"HEE"},
    {"fd":"6806","ar":"سبارتا روتردام","tla":"SPA"},
    {"fd":"718","ar":"جو أهيد إيجلز","tla":"GOA"},
    {"fd":"684","ar":"بي إي سي زوله","tla":"ZWO"},
    {"fd":"1920","ar":"فورتونا سيتارد","tla":"SIT"},
    {"fd":"670","ar":"إكسيلسيور","tla":"EXC"},
    {"fd":"1909","ar":"كامبوير","tla":"CAM"},
    {"fd":"672","ar":"فيلم الثاني","tla":"WII"},
    {"fd":"680","ar":"إيه دي أو دين هاخ","tla":"ADO"},
    {"fd":"1912","ar":"تيلستار","tla":"TEL"}
  ]'::jsonb;
begin
  select id into v_league_id
  from football_data.leagues
  where btrim(name) = 'الدوري الهولندي';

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

-- Verification (expect 18 rows, 18 distinct football-data ids):
-- select t.name, t.short_name, m.external_id
--   from football_data.teams t
--   join football_data.leagues l on l.id = t.league_id
--   join football_data.external_identity_map m
--     on m.canonical_id = t.id
--    and m.external_source = 'football-data'
--    and m.canonical_table = 'team'
--  where btrim(l.name) = 'الدوري الهولندي'
--  order by t.name;
-- Duplicates check (expect 0 rows):
-- select name, count(*) from football_data.teams
--  where btrim(name) in ('أيندهوفن','فينورد','أياكس','تفينتي','نايميخن')
--  group by name having count(*) > 1;
