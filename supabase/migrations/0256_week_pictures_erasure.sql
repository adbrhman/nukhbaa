-- ============================================================================
-- Migration 0256: deleting an account also erases its week pictures
-- (script rdm09a, docs/handoff/additions-roadmap-plan.md R10a1)
--
-- Why: 0204 erases every crowning picture of a deleted account, and the
-- published deletion page promises it. The week champion and week podium
-- (0231) came later and their pictures were not erased: the photo of a
-- deleted player stayed on the week's card. Google Play asks for the data
-- tied to a deleted account to be deleted
-- (support.google.com/googleplay/android-developer/answer/13327111).
--
-- How:
-- 1. The two change guards of 0231 let ONE change through on a superseded
--    row: its picture erased, when the row's account is deleted. Without it
--    the erasure would raise and the whole deletion would fail.
-- 2. A trigger on identity.users.deleted_at erases the pictures, as 0187
--    (support) and 0216 (chat) do. identity.delete_account is not replaced.
-- 3. Once: the week pictures of accounts ALREADY deleted are erased.
--
-- The crowning records (week, player, points) stay. Nothing of a live
-- account is written. Safe to re-run.
-- ============================================================================

begin;

create or replace function competition.week_champions_guard_change()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'week_champions: a crowning is never deleted'
      using errcode = 'check_violation';
  end if;
  if old.superseded_at is not null
     and not (
       new.photo_bytes is null
       and new.photo_mime is null
       and new.photo_updated_at is null
       and new.superseded_at is not distinct from old.superseded_at
       and new.superseded_by is not distinct from old.superseded_by
       and exists (
         select 1 from identity.users u
          where u.id = old.user_id and u.deleted_at is not null
       )
     ) then
    raise exception 'week_champions: a superseded crowning is final'
      using errcode = 'check_violation';
  end if;
  if (new.id, new.week_start, new.user_id, new.points, new.exact_count,
      new.decided_count, new.source, new.reason, new.crowned_at,
      new.crowned_by)
     is distinct from
     (old.id, old.week_start, old.user_id, old.points, old.exact_count,
      old.decided_count, old.source, old.reason, old.crowned_at,
      old.crowned_by) then
    raise exception
      'week_champions: only the picture may change, or the crowning is superseded'
      using errcode = 'check_violation';
  end if;
  return new;
end
$$;

create or replace function competition.week_podium_guard_change()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'week_podium: a place is never deleted'
      using errcode = 'check_violation';
  end if;
  if old.superseded_at is not null
     and not (
       new.photo_bytes is null
       and new.photo_mime is null
       and new.photo_updated_at is null
       and new.superseded_at is not distinct from old.superseded_at
       and new.superseded_by is not distinct from old.superseded_by
       and exists (
         select 1 from identity.users u
          where u.id = old.user_id and u.deleted_at is not null
       )
     ) then
    raise exception 'week_podium: a superseded place is final'
      using errcode = 'check_violation';
  end if;
  if (new.id, new.week_start, new.place, new.user_id, new.points,
      new.exact_count, new.decided_count, new.set_at, new.set_by)
     is distinct from
     (old.id, old.week_start, old.place, old.user_id, old.points,
      old.exact_count, old.decided_count, old.set_at, old.set_by) then
    raise exception
      'week_podium: only the picture may change, or the place is superseded'
      using errcode = 'check_violation';
  end if;
  return new;
end
$$;

create or replace function competition.forget_deleted_week_pictures()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.deleted_at is not null and old.deleted_at is null then
    update competition.week_champions
       set photo_bytes = null, photo_mime = null, photo_updated_at = null
     where user_id = new.id and photo_bytes is not null;
    update competition.week_podium
       set photo_bytes = null, photo_mime = null, photo_updated_at = null
     where user_id = new.id and photo_bytes is not null;
  end if;
  return new;
end
$$;

comment on function competition.forget_deleted_week_pictures() is
  'Erases the week champion and week podium pictures of an account when it '
  'is deleted (0256). The crowning records stay.';

revoke all on function competition.forget_deleted_week_pictures()
  from public, anon, authenticated;

drop trigger if exists users_forget_week_pictures on identity.users;
create trigger users_forget_week_pictures
  after update of deleted_at on identity.users
  for each row
  execute function competition.forget_deleted_week_pictures();

-- Once: the week pictures of accounts deleted before this migration.
update competition.week_champions c
   set photo_bytes = null, photo_mime = null, photo_updated_at = null
  from identity.users u
 where u.id = c.user_id and u.deleted_at is not null
   and c.photo_bytes is not null;

update competition.week_podium p
   set photo_bytes = null, photo_mime = null, photo_updated_at = null
  from identity.users u
 where u.id = p.user_id and u.deleted_at is not null
   and p.photo_bytes is not null;

insert into ops.applied_migrations (version)
values ('0256_week_pictures_erasure')
on conflict (version) do nothing;

commit;

-- Verification (read-only):
--  select version from ops.applied_migrations
--   where version = '0256_week_pictures_erasure';                   -- 1 row
--  select count(*) from competition.week_champions c
--   join identity.users u on u.id = c.user_id
--  where u.deleted_at is not null and c.photo_bytes is not null;    -- 0
--  select count(*) from competition.week_podium p
--   join identity.users u on u.id = p.user_id
--  where u.deleted_at is not null and p.photo_bytes is not null;    -- 0
--  select tgname from pg_trigger
--   where tgname = 'users_forget_week_pictures';                    -- 1 row
