-- End-to-end test for migration 0234: the record of every change to the
-- Play minimum build. A change is kept with its previous and new figure,
-- who, when and why; a clear and a repeat are kept too; malformed rows are
-- refused by the constraint that names the reason; a kept row is never
-- changed or deleted; the table is server-only; the migration recorded
-- itself. Rolled back at the end, so it can run any number of times on the
-- same database.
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

-- 'none' when [stmt] runs; otherwise 'SQLSTATE/constraint' of the refusal, so
-- a typo in a statement cannot pass as the refusal under test.
create function pg_temp.refusal(stmt text) returns text
language plpgsql as $$
declare
  v_state text;
  v_constraint text;
begin
  execute stmt;
  return 'none';
exception when others then
  get stacked diagnostics v_state = returned_sqlstate,
                          v_constraint = constraint_name;
  return v_state || '/' || coalesce(v_constraint, '');
end $$;

insert into auth.users (id, email, email_confirmed_at) values
  ('00000000-0234-4000-8234-000000000001', 'pm1@t.io', now()),
  ('00000000-0234-4000-8234-000000000002', 'pm2@t.io', now());
insert into identity.users (id, email, display_name, role) values
  ('00000000-0234-4000-8234-000000000001', 'pm1@t.io', 'Owner One', 'admin'),
  ('00000000-0234-4000-8234-000000000002', 'pm2@t.io', 'Owner Two', 'admin');

-- The first change: nothing was set, an owner sets 845.
insert into ops.play_min_build_changes
  (previous_build, new_build, changed_by, reason)
values (null, 845, '00000000-0234-4000-8234-000000000001',
        'first version live in Play');

select pg_temp.check(
  (select count(*) = 1
          and min(changed_at) is not null
          and min(previous_build) is null
          and min(new_build) = 845
          and min(changed_by::text) = '00000000-0234-4000-8234-000000000001'
          and min(reason) = 'first version live in Play'
     from ops.play_min_build_changes),
  'a change is kept with its figures, its account, its time and its reason');

-- Raised by the other owner, then taken back. Each is a new row; ids order
-- them, whatever the clock says (one transaction gives every row the same
-- now()).
insert into ops.play_min_build_changes
  (previous_build, new_build, changed_by, reason)
values (845, 900, '00000000-0234-4000-8234-000000000002',
        'raised after the fix shipped in 900');
insert into ops.play_min_build_changes
  (previous_build, new_build, changed_by, reason)
values (900, null, '00000000-0234-4000-8234-000000000001',
        'taken back: 900 is not live yet');

select pg_temp.check(
  (select count(*) = 3 from ops.play_min_build_changes),
  'a minimum raised or taken back leaves every earlier row');

select pg_temp.check(
  (select previous_build = 900 and new_build is null
          and changed_by = '00000000-0234-4000-8234-000000000001'
     from ops.play_min_build_changes
    order by id desc limit 1),
  'the latest row is the clear, from the figure it replaced');

select pg_temp.check(
  (select count(*) = 1
     from ops.play_min_build_changes
    where previous_build = 845 and new_build = 900
      and changed_by = '00000000-0234-4000-8234-000000000002'),
  'the raise keeps both figures and the account that made it');

-- Setting the same number again, and clearing a minimum that was not set,
-- are still changes.
select pg_temp.check(
  pg_temp.refusal($q$insert into ops.play_min_build_changes
    (previous_build, new_build, changed_by, reason)
    values (900, 900, '00000000-0234-4000-8234-000000000001', 'same again')$q$)
    = 'none',
  'the same figure set again is kept');

select pg_temp.check(
  pg_temp.refusal($q$insert into ops.play_min_build_changes
    (previous_build, new_build, changed_by, reason)
    values (null, null, '00000000-0234-4000-8234-000000000001', 'nothing set')$q$)
    = 'none',
  'a clear of an unset minimum is kept');

-- Refusals, each by the constraint that says why.
select pg_temp.check(
  pg_temp.refusal($q$insert into ops.play_min_build_changes
    (previous_build, new_build, changed_by, reason)
    values (0, 845, '00000000-0234-4000-8234-000000000001', 'x')$q$)
    = '23514/play_min_build_changes_previous_positive',
  'a previous figure below 1 is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into ops.play_min_build_changes
    (previous_build, new_build, changed_by, reason)
    values (845, 0, '00000000-0234-4000-8234-000000000001', 'x')$q$)
    = '23514/play_min_build_changes_new_positive',
  'a new figure of 0 is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into ops.play_min_build_changes
    (previous_build, new_build, changed_by, reason)
    values (845, -5, '00000000-0234-4000-8234-000000000001', 'x')$q$)
    = '23514/play_min_build_changes_new_positive',
  'a negative new figure is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into ops.play_min_build_changes
    (previous_build, new_build, changed_by, reason)
    values (845, 900, '00000000-0234-4000-8234-000000000001', '')$q$)
    = '23514/play_min_build_changes_reason_check',
  'an empty reason is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into ops.play_min_build_changes
    (previous_build, new_build, changed_by, reason)
    values (845, 900, '00000000-0234-4000-8234-000000000001', '   ')$q$)
    = '23514/play_min_build_changes_reason_check',
  'a reason of blanks only is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into ops.play_min_build_changes
    (previous_build, new_build, changed_by, reason)
    values (845, 900, '00000000-0234-4000-8234-000000000001',
            repeat('x', 201))$q$)
    = '23514/play_min_build_changes_reason_check',
  'a reason of 201 characters is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into ops.play_min_build_changes
    (previous_build, new_build, changed_by, reason)
    values (845, 900, '00000000-0234-4000-8234-000000000001',
            repeat('x', 200))$q$)
    = 'none',
  'a reason of 200 characters is kept');

select pg_temp.check(
  pg_temp.refusal($q$insert into ops.play_min_build_changes
    (previous_build, new_build, changed_by, reason)
    values (845, 900, '00000000-0234-4000-8234-000000000001', null)$q$)
    like '23502/%',
  'a change without a reason is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into ops.play_min_build_changes
    (previous_build, new_build, changed_by, reason)
    values (845, 900, null, 'no account')$q$)
    like '23502/%',
  'a change without an account is refused');

select pg_temp.check(
  pg_temp.refusal($q$insert into ops.play_min_build_changes
    (previous_build, new_build, changed_by, reason)
    values (845, 900, '00000000-0234-4000-8234-0000000000ff', 'no such account')$q$)
    = '23503/play_min_build_changes_changed_by_fkey',
  'a change is by an existing account');

-- Append-only.
select pg_temp.check(
  pg_temp.refusal($q$update ops.play_min_build_changes
    set new_build = 1 where new_build = 845$q$) like '23514/%',
  'a kept change is never altered');

select pg_temp.check(
  pg_temp.refusal($q$delete from ops.play_min_build_changes$q$)
    like '23514/%',
  'a kept change is never deleted');

-- Nothing is open to the API roles.
select pg_temp.check(
  (select relrowsecurity
     from pg_class
    where oid = 'ops.play_min_build_changes'::regclass)
  and not has_table_privilege('anon',
        'ops.play_min_build_changes', 'select')
  and not has_table_privilege('authenticated',
        'ops.play_min_build_changes', 'select')
  and not has_table_privilege('authenticated',
        'ops.play_min_build_changes', 'insert')
  and not has_table_privilege('authenticated',
        'ops.play_min_build_changes', 'update')
  and not has_table_privilege('authenticated',
        'ops.play_min_build_changes', 'delete'),
  'the table is server-only: RLS on, nothing granted to anon or authenticated');

select pg_temp.check(
  (select count(*) = 1 from ops.applied_migrations
    where version = '0234_play_min_build_changes'),
  'the migration recorded itself');

rollback;
