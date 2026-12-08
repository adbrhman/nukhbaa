-- The most writes an admin made within one minute (sec07, R6 and R11,
-- decision d6 of the admin-permissions plan) -- READ ONLY.
--
-- One SELECT, nothing written. Paste it into the Supabase SQL Editor. One
-- line an admin, the busiest first: his writes in all, the most within any
-- 60 seconds, when that was (Riyadh), what those writes were (ids shown as
-- {id}), and the most suspensions within 60 seconds. The source is
-- admin.admin_activity_log (0224): only writes answered below 400 on the
-- admin paths, and only since it was applied (first line shows from when).
with w as (
  select a.actor_id, a.occurred_at,
         count(*) over last_min as in_minute,
         count(*) filter (
           where a.method = 'POST' and a.path like '/admin/users/%/suspend'
         ) over last_min as suspends_in_minute
  from admin.admin_activity_log a
  window last_min as (
    partition by a.actor_id order by a.occurred_at
    range between interval '60 seconds' preceding and current row
  )
),
peak as (
  select distinct on (actor_id) actor_id, in_minute, occurred_at
  from w
  order by actor_id, in_minute desc, occurred_at desc
),
totals as (
  select actor_id, count(*) as writes, min(occurred_at) as first_at,
         max(suspends_in_minute) as max_suspends
  from w
  group by actor_id
)
select u.display_name as admin_name,
       t.writes as writes_total,
       p.in_minute as max_per_minute,
       t.max_suspends as max_suspends_per_minute,
       to_char(p.occurred_at at time zone 'Asia/Riyadh',
               'YYYY-MM-DD HH24:MI') as peak_at,
       (select string_agg(k.line || ' x' || k.n, ' | ' order by k.n desc)
        from (
          select a.method || ' ' || regexp_replace(
                   a.path, '[0-9a-fA-F]{8}-[0-9a-fA-F-]{27}', '{id}', 'g'
                 ) as line,
                 count(*) as n
          from admin.admin_activity_log a
          where a.actor_id = p.actor_id
            and a.occurred_at between p.occurred_at - interval '60 seconds'
                                  and p.occurred_at
          group by 1
        ) k) as peak_writes,
       to_char(t.first_at at time zone 'Asia/Riyadh', 'YYYY-MM-DD') as since
from peak p
join totals t on t.actor_id = p.actor_id
join identity.users u on u.id = p.actor_id
order by p.in_minute desc, t.writes desc;
