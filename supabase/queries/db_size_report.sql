-- Database size report (db02b, docs/handoff/free-tier-plan.md).
--
-- Read-only: one SELECT, run by the owner in the Supabase SQL Editor.
-- Sections:
--   0_size             -- database size (mb) and its share of the 500 MB
--                         limit (extra, %); the date the counters started.
--   1_top_tables       -- the 15 largest tables: rows (an estimate from
--                         the last analyze), total mb, and index mb (extra).
--   2_unused_indexes   -- the 15 largest indexes never scanned since the
--                         counters started (not unique, not a primary key).
--                         Check a line before dropping: an index may serve
--                         a foreign key or a rare monthly query.
--   3_source_length    -- prediction.fixture_prediction_changes.source:
--                         row count, mb of source text, average length
--                         (extra); then how many rows are longer than 80
--                         characters and the mb that cutting them to 80
--                         would have saved. The same rows are measured:
--                         the saving of db04b applies to new rows only.
with sz as (
  select pg_database_size(current_database())::numeric as bytes
),
tables as (
  select n.nspname || '.' || c.relname as item,
         greatest(c.reltuples, 0)::bigint as rows_n,
         pg_total_relation_size(c.oid)::numeric as total_bytes,
         pg_indexes_size(c.oid)::numeric as index_bytes
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
  where c.relkind in ('r', 'm')
    and n.nspname not in ('pg_catalog', 'information_schema')
    and n.nspname not like 'pg_toast%'
),
top_tables as (
  select item, rows_n, total_bytes, index_bytes
  from tables
  order by total_bytes desc
  limit 15
),
unused as (
  select s.schemaname || '.' || s.relname || ' / ' || s.indexrelname as item,
         pg_relation_size(s.indexrelid)::numeric as bytes
  from pg_stat_user_indexes s
  join pg_index i on i.indexrelid = s.indexrelid
  where s.idx_scan = 0
    and not i.indisunique
    and not i.indisprimary
  order by bytes desc
  limit 15
),
src as (
  select count(*) as n,
         coalesce(sum(length(source)), 0)::numeric as chars,
         avg(length(source)) as mean_len,
         count(*) filter (where length(source) > 80) as long_n,
         coalesce(sum(greatest(length(source) - 80, 0)), 0)::numeric
           as cut_chars
  from prediction.fixture_prediction_changes
)
select '0_size' as section,
       'database size; extra = % of 500 MB' as item,
       null::bigint as rows_n,
       round(bytes / 1048576, 1) as mb,
       round(100 * bytes / 524288000, 1) as extra
from sz
union all
select '0_size',
       'counters since ' || coalesce(stats_reset::text, 'unknown'),
       null, null, null
from pg_stat_database
where datname = current_database()
union all
select '1_top_tables', item, rows_n,
       round(total_bytes / 1048576, 1),
       round(index_bytes / 1048576, 1)
from top_tables
union all
select '2_unused_indexes', item, null,
       round(bytes / 1048576, 2), null
from unused
union all
select '3_source_length',
       'all rows; extra = average length in characters',
       n, round(chars / 1048576, 2), round(mean_len, 1)
from src
union all
select '3_source_length',
       'rows over 80 characters; mb = saved if cut to 80',
       long_n, round(cut_chars / 1048576, 2), null
from src
order by 1, 4 desc nulls last;
