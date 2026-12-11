-- Monthly cleanup (db04a, docs/handoff/free-tier-plan.md).
--
-- Run by the owner in the Supabase SQL Editor, about once a month. One
-- statement. As written it is a PREVIEW and writes nothing: change
-- `apply` to true in `params` to delete. Two kinds of row go, both older
-- than 30 days (`cutoff`), and nothing else:
--
--   1. ops.frame_reports (app-session frame counts). Kept even when old,
--      because PostgresRetiredBuildReader.playersSql reads them:
--        - the first Android row of every build (it dates the build);
--        - the newest Android row of every player (it names the build the
--          player runs now);
--        - the newest row of every player on any platform (the rule the
--          manual cleanup of 2026-12-11 used).
--      The admin frame dashboard reads at most 30 days
--      (AdminGetFrameStats.maxDays), so nothing it shows is lost.
--   2. notification.notifications that the player has READ (read_at is
--      set) more than 30 days ago. An unread row is never deleted, however
--      old. The inbox lists newest first, so old read rows are not missed.
--
-- Output, two lines: the table, how many rows qualify (candidates), how
-- many this run deleted (0 while apply is false), and how many rows older
-- than the cutoff stay (kept_old).
--
-- Space: a delete frees rows for reuse but does not shrink the files, and
-- the 500 MB limit counts the files. To give the space back, run these
-- two statements one at a time AFTER the delete, as on 2026-12-11:
--   vacuum full ops.frame_reports;
--   vacuum full notification.notifications;
-- (each locks its table while it runs; the server waits, nothing is lost).
--
-- Safe to run twice: the second run finds nothing left to delete.
with params as (
  select false as apply,
         now() - interval '30 days' as cutoff
),
first_android_row_of_build as (
  select distinct on (build) id
  from ops.frame_reports
  where platform = 'android'
  order by build, reported_at, id
),
newest_android_row_of_player as (
  select distinct on (user_id) id
  from ops.frame_reports
  where platform = 'android'
  order by user_id, reported_at desc, id desc
),
newest_row_of_player as (
  select distinct on (user_id) id
  from ops.frame_reports
  order by user_id, reported_at desc, id desc
),
old_reports as (
  select r.id
  from ops.frame_reports r, params p
  where r.reported_at < p.cutoff
    and r.id not in (select id from first_android_row_of_build)
    and r.id not in (select id from newest_android_row_of_player)
    and r.id not in (select id from newest_row_of_player)
),
old_notices as (
  select n.id
  from notification.notifications n, params p
  where n.read_at is not null
    and n.read_at < p.cutoff
),
deleted_reports as (
  delete from ops.frame_reports
  where id in (select id from old_reports)
    and (select apply from params)
  returning 1
),
deleted_notices as (
  delete from notification.notifications
  where id in (select id from old_notices)
    and (select apply from params)
  returning 1
)
select 'ops.frame_reports' as item,
       (select count(*) from old_reports) as candidates,
       (select count(*) from deleted_reports) as deleted,
       (select count(*) from ops.frame_reports r, params p
         where r.reported_at < p.cutoff)
         - (select count(*) from old_reports) as kept_old
union all
select 'notification.notifications',
       (select count(*) from old_notices),
       (select count(*) from deleted_notices),
       (select count(*) from notification.notifications n, params p
         where n.created_at < p.cutoff)
         - (select count(*) from old_notices);
