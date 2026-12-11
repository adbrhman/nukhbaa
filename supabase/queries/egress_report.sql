-- Egress report (db02a, docs/handoff/free-tier-plan.md).
--
-- Read-only: one SELECT, run by the owner in the Supabase SQL Editor.
-- Sections:
--   0_window      -- how long pg_stat_statements has been counting.
--   1_top_by_rows -- the 25 statements that returned the most rows.
--   2_images_db   -- pictures kept in the database: count and size.
--   3_image_reads -- picture reads and their estimated size: rows returned
--                    times the average stored picture. An approximation: a
--                    row without a picture is counted as one with it.
--   4_storage     -- files in Supabase Storage, per bucket (their downloads
--                    are not counted in the database: see the Usage page).
with since as (
  select stats_reset,
         greatest(extract(epoch from now() - stats_reset) / 86400, 1)::numeric
           as days
  from extensions.pg_stat_statements_info
),
stats as (
  select r.rolname::text as role_name, s.query, s.calls, s.rows
  from extensions.pg_stat_statements s
  join pg_roles r on r.oid = s.userid
  where s.dbid = (select oid from pg_database
                  where datname = current_database())
),
top_statements as (
  select role_name, query, calls, rows
  from stats
  order by rows desc
  limit 25
),
images as (
  select 'avatar' as kind, octet_length(avatar_bytes) as len
  from identity.users where avatar_bytes is not null
  union all
  select 'month_photo', octet_length(photo_bytes)
  from competition.month_champions where photo_bytes is not null
  union all
  select 'month_photo', octet_length(photo_bytes)
  from competition.month_podium where photo_bytes is not null
  union all
  select 'week_photo', octet_length(photo_bytes)
  from competition.week_champions where photo_bytes is not null
  union all
  select 'week_photo', octet_length(photo_bytes)
  from competition.week_podium where photo_bytes is not null
  union all
  select 'cup_photo', octet_length(photo_bytes)
  from gamification.h2h_cup_title_photos
  union all
  select 'support_image', octet_length(image_bytes)
  from support.messages where image_bytes is not null
),
image_totals as (
  select kind, count(*) as files, sum(len)::numeric as total, avg(len) as mean
  from images
  group by kind
),
read_patterns (kind, pattern) as (
  values
    ('avatar', 'select\s+avatar_bytes'),
    ('month_photo', 'select\s+photo_bytes.*competition\.month_champions'),
    ('week_photo', 'select\s+photo_bytes.*competition\.week_champions'),
    ('cup_photo', 'select\s+photo_bytes.*gamification\.h2h_cup_title_photos'),
    ('support_image', 'select\s+m\.image_bytes')
),
image_reads as (
  select p.kind, sum(s.calls)::bigint as calls, sum(s.rows)::bigint as rows
  from read_patterns p
  join stats s on s.query ~* p.pattern
  group by p.kind
)
select '0_window' as section,
       'counting since ' || coalesce(stats_reset::text, 'unknown')
         || ' (' || round(days, 1) || ' days)' as item,
       null::text as role_name,
       null::bigint as calls,
       null::bigint as row_count,
       null::numeric as mb,
       null::numeric as mb_per_day
from since
union all
select '1_top_by_rows',
       left(regexp_replace(query, '\s+', ' ', 'g'), 200),
       role_name, calls, rows, null, null
from top_statements
union all
select '2_images_db', kind, null, null, files, round(total / 1048576, 2), null
from image_totals
union all
select '3_image_reads', i.kind, null, i.calls, i.rows,
       round(i.rows * t.mean / 1048576, 2),
       round(i.rows * t.mean / 1048576 / w.days, 2)
from image_reads i
left join image_totals t on t.kind = i.kind
cross join since w
union all
select '4_storage', bucket_id, null, null, count(*),
       round(coalesce(sum((metadata->>'size')::bigint), 0) / 1048576.0, 2), null
from storage.objects
group by bucket_id
order by 1, 5 desc nulls last;
