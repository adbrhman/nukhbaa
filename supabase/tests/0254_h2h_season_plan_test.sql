-- Migration 0254: the season plan. Rolled back at the end.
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

select pg_temp.check(
  (select count(*) from ops.applied_migrations
    where version = '0254_h2h_season_plan') = 1,
  '0254 is recorded');
select pg_temp.check(
  gamification.h2h_cup_bracket_day('round32', date '2027-03-01') = 1
  and gamification.h2h_cup_bracket_day('final', date '2027-03-01') = 5,
  'March has five cup days');
select pg_temp.check(
  gamification.h2h_cup_bracket_day('final', date '2026-12-01') = 4,
  'December keeps its days');

rollback;
