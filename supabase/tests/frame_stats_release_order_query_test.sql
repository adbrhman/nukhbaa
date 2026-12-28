-- End-to-end test of PostgresFrameReportRepository totals (rdm02): builds
-- come in release order (first report ever), not by newest report, and the
-- limit keeps the newest releases still reporting. The PREPARE statement is
-- the adapter's constant with @since and @max_builds turned into $1 and $2.
-- Rolled back at the end.
\set ON_ERROR_STOP on
begin;

create function pg_temp.check(ok boolean, label text) returns void
language plpgsql as $$
begin
  if ok is not true then
    raise exception 'FAILED: %', label;
  end if;
  raise notice 'ok - %', label;
end $$;

PREPARE frame_totals(timestamptz, bigint) AS
WITH seen AS (
  SELECT build, platform,
    min(reported_at) AS first_seen,
    max(reported_at) AS last_seen
  FROM ops.frame_reports
  GROUP BY build, platform
),
newest AS (
  SELECT build
  FROM seen
  GROUP BY build
  HAVING max(last_seen) >= $1
  ORDER BY min(first_seen) DESC
  LIMIT $2
)
SELECT * FROM (
  SELECT
    NULL::text AS build,
    NULL::text AS platform,
    count(*)::bigint AS reports,
    count(DISTINCT user_id)::bigint AS users,
    coalesce(sum(frames), 0)::bigint AS frames,
    coalesce(sum(slow_frames), 0)::bigint AS slow_frames,
    coalesce(sum(frozen_frames), 0)::bigint AS frozen_frames,
    coalesce(max(worst_frame_ms), 0)::bigint AS worst_frame_ms,
    max(reported_at) AS last_reported_at,
    0 AS ord,
    NULL::timestamptz AS first_seen
  FROM ops.frame_reports
  WHERE reported_at >= $1
  UNION ALL
  SELECT
    r.build,
    r.platform,
    count(*)::bigint,
    count(DISTINCT r.user_id)::bigint,
    coalesce(sum(r.frames), 0)::bigint,
    coalesce(sum(r.slow_frames), 0)::bigint,
    coalesce(sum(r.frozen_frames), 0)::bigint,
    coalesce(max(r.worst_frame_ms), 0)::bigint,
    max(r.reported_at),
    1,
    s.first_seen
  FROM ops.frame_reports r
  JOIN seen s ON s.build = r.build AND s.platform = r.platform
  WHERE r.reported_at >= $1
    AND r.build IN (SELECT build FROM newest)
  GROUP BY r.build, r.platform, s.first_seen
) totals
ORDER BY ord, first_seen DESC NULLS LAST, platform;

insert into auth.users (id, email, email_confirmed_at)
select ('00000000-0302-4000-8302-00000000000' || n)::uuid, 'f' || n || '@t.io', now()
  from generate_series(1, 2) n;
insert into identity.users (id, email, display_name)
select ('00000000-0302-4000-8302-00000000000' || n)::uuid, 'f' || n || '@t.io', 'F ' || n
  from generate_series(1, 2) n;

insert into ops.frame_reports
  (user_id, reported_at, build, platform, refresh_rate_hz, frames,
   slow_frames, frozen_frames, worst_frame_ms) values
  ('00000000-0302-4000-8302-000000000001', '2026-09-01 10:00Z', 'gone000', 'android', 60, 100, 1, 0, 20),
  ('00000000-0302-4000-8302-000000000001', '2026-09-05 10:00Z', 'gone000', 'android', 60, 100, 1, 0, 20),
  ('00000000-0302-4000-8302-000000000001', '2026-09-20 10:00Z', 'ddd3333', 'android', 60, 100, 1, 0, 20),
  ('00000000-0302-4000-8302-000000000001', '2026-10-19 10:00Z', 'ddd3333', 'android', 60, 100, 1, 0, 20),
  ('00000000-0302-4000-8302-000000000002', '2026-10-01 10:00Z', 'aaa1111', 'android', 60, 100, 1, 0, 20),
  ('00000000-0302-4000-8302-000000000002', '2026-10-20 10:00Z', 'aaa1111', 'android', 60, 100, 1, 0, 20),
  ('00000000-0302-4000-8302-000000000002', '2026-10-12 10:00Z', 'bbb2222', 'android', 60, 100, 1, 0, 20),
  ('00000000-0302-4000-8302-000000000002', '2026-10-15 10:00Z', 'bbb2222', 'android', 60, 100, 1, 0, 20);

create temp table out as execute frame_totals('2026-10-10 00:00Z', 2);
do $$
begin
  perform pg_temp.check(
    (select array_agg(build) from out where ord = 1)
      = array['bbb2222', 'aaa1111'],
    'the two newest releases, newest first');
  perform pg_temp.check(
    (select reports from out where ord = 0) = 5,
    'the overall row counts the window only');
end $$;

rollback;
