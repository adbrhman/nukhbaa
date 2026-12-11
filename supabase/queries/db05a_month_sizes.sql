-- Month sizes report (db05a, docs/handoff/free-tier-plan.md).
--
-- Read-only: one SELECT, run by the owner in the Supabase SQL Editor. It
-- reads five tables once (inside the database; nothing leaves it).
-- One row per table and month:
--   section       -- the table (or 'gamification.events:type' for the
--                    events' event_type).
--   item          -- the month, as 'YYYY-MM'.
--                    * Tables with a participant: the month of the season
--                      the participant belongs to, from its 'MM/YYYY' label
--                      (the rule GET /months and the sporting-season
--                      standings use). 'other' = a season whose label is not
--                      a month; 'unlinked' = a row whose participant has no
--                      season row.
--                    * gamification.events: the Riyadh month of occurred_at.
--   rows_n        -- rows of that month.
--   row_mb        -- bytes of the rows themselves (pg_column_size), in mb.
--   est_total_mb  -- an approximation: the month's share of the rows,
--                    applied to the whole table with its indexes and toast
--                    (pg_total_relation_size). Indexes do not shrink in
--                    proportion, and a delete frees nothing until a
--                    vacuum full.
--   pct           -- the month's share of the table's rows' bytes.
with months as (
  select id as season_id,
         case when length(label) = 7 and label ~ '^[0-9]{2}/[0-9]{4}$'
              then substr(label, 4, 4) || '-' || substr(label, 1, 2)
              else 'other'
         end as month
  from competition.seasons
),
seat as (
  select p.id as participant_id, m.month
  from competition.participants p
  join months m on m.season_id = p.season_id
),
rows_by_month as (
  select 'prediction.fixture_predictions' as tbl,
         coalesce(s.month, 'unlinked') as month,
         count(*) as n,
         sum(pg_column_size(t.*))::numeric as bytes
  from prediction.fixture_predictions t
  left join seat s on s.participant_id = t.participant_id
  group by 2
  union all
  select 'scoring.fixture_scores',
         coalesce(s.month, 'unlinked'),
         count(*),
         sum(pg_column_size(t.*))::numeric
  from scoring.fixture_scores t
  left join seat s on s.participant_id = t.participant_id
  group by 2
  union all
  select 'prediction.fixture_prediction_changes',
         coalesce(s.month, 'unlinked'),
         count(*),
         sum(pg_column_size(t.*))::numeric
  from prediction.fixture_prediction_changes t
  left join seat s on s.participant_id = t.participant_id
  group by 2
  union all
  select 'ledger.fixture_point_entries',
         coalesce(s.month, 'unlinked'),
         count(*),
         sum(pg_column_size(t.*))::numeric
  from ledger.fixture_point_entries t
  left join seat s on s.participant_id = t.participant_id
  group by 2
  union all
  select 'gamification.events',
         to_char(t.occurred_at at time zone 'Asia/Riyadh', 'YYYY-MM'),
         count(*),
         sum(pg_column_size(t.*))::numeric
  from gamification.events t
  group by 2
  union all
  select 'gamification.events:type',
         t.event_type,
         count(*),
         sum(pg_column_size(t.*))::numeric
  from gamification.events t
  group by 2
),
totals as (
  select 'prediction.fixture_predictions' as tbl,
         pg_total_relation_size('prediction.fixture_predictions'::regclass)::numeric
           as total_bytes
  union all
  select 'scoring.fixture_scores',
         pg_total_relation_size('scoring.fixture_scores'::regclass)::numeric
  union all
  select 'prediction.fixture_prediction_changes',
         pg_total_relation_size('prediction.fixture_prediction_changes'::regclass)::numeric
  union all
  select 'ledger.fixture_point_entries',
         pg_total_relation_size('ledger.fixture_point_entries'::regclass)::numeric
  union all
  select 'gamification.events',
         pg_total_relation_size('gamification.events'::regclass)::numeric
  union all
  select 'gamification.events:type',
         pg_total_relation_size('gamification.events'::regclass)::numeric
)
select r.tbl as section,
       r.month as item,
       r.n as rows_n,
       round(r.bytes / 1048576, 2) as row_mb,
       round(r.bytes / nullif(sum(r.bytes) over (partition by r.tbl), 0)
             * t.total_bytes / 1048576, 1) as est_total_mb,
       round(100 * r.bytes / nullif(sum(r.bytes) over (partition by r.tbl), 0),
             1) as pct
from rows_by_month r
join totals t on t.tbl = r.tbl
order by r.tbl, r.month;
