-- End-to-end test for migration 0231 (script 413): the week window in Riyadh
-- time, one active champion per week, the archived replacement, the podium,
-- the notices and the owner's week_crowning switch. Rolled back at the end,
-- so it can run any number of times on the same database.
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

-- True when [stmt] raises an error whose message holds [needle]; false when
-- it runs; any other error fails the test (a typo cannot pass as a refusal).
create function pg_temp.refused(stmt text, needle text) returns boolean
language plpgsql as $$
begin
  execute stmt;
  return false;
exception when others then
  if position(needle in sqlerrm) > 0 then
    return true;
  end if;
  raise exception 'WRONG ERROR for [%]: %', left(stmt, 90), sqlerrm;
end $$;

create function pg_temp.u(n integer) returns uuid
language sql immutable as $$
  select ('00000000-0000-4000-8231-00000000000' || n)::uuid
$$;

-- Players 1..6 play the month; player 7 is the owner seat.
insert into competition.competitions (id, name, format, visibility) values
  ('c2310000-0000-4000-8000-000000000001', 'Monthly', 'football_scoreline', 'public');
insert into competition.seasons (id, competition_id, label, start_at, end_at) values
  ('c2310000-0000-4000-8000-000000000010', 'c2310000-0000-4000-8000-000000000001',
   '11/2026', '2026-10-31 21:00Z', '2026-11-30 21:00Z');

-- Monday 2026-11-02 and Monday 2026-11-09 start at 21:00Z the day before.
--   fa  Sun 21:30Z = Mon 00:30 Riyadh  -> week 2026-11-02
--   fb  Sun 20:30Z = Sun 23:30 Riyadh  -> week 2026-11-02
--   fc  Sun 21:30Z = Mon 00:30 Riyadh  -> week 2026-11-09
--   fh  hidden match in week 2026-11-02
--   ft  test match in week 2026-11-02
insert into competition.fixture_schedules
  (fixture_id, home_team, away_team, kickoff_at, hidden_at, is_test) values
  ('c2310000-0000-4000-8000-0000000000f1', 'Home A', 'Away A', '2026-11-01 21:30Z', null, false),
  ('c2310000-0000-4000-8000-0000000000f2', 'Home B', 'Away B', '2026-11-08 20:30Z', null, false),
  ('c2310000-0000-4000-8000-0000000000f3', 'Home C', 'Away C', '2026-11-08 21:30Z', null, false),
  ('c2310000-0000-4000-8000-0000000000f4', 'Home H', 'Away H', '2026-11-04 18:00Z', '2026-11-04 12:00Z', false),
  ('c2310000-0000-4000-8000-0000000000f5', 'Home T', 'Away T', '2026-11-05 18:00Z', null, true);
insert into competition.season_fixtures (season_id, fixture_id, display_order) values
  ('c2310000-0000-4000-8000-000000000010', 'c2310000-0000-4000-8000-0000000000f1', 0),
  ('c2310000-0000-4000-8000-000000000010', 'c2310000-0000-4000-8000-0000000000f2', 1),
  ('c2310000-0000-4000-8000-000000000010', 'c2310000-0000-4000-8000-0000000000f3', 2),
  ('c2310000-0000-4000-8000-000000000010', 'c2310000-0000-4000-8000-0000000000f4', 3),
  ('c2310000-0000-4000-8000-000000000010', 'c2310000-0000-4000-8000-0000000000f5', 4);

do $$
declare
  n integer;
  u uuid;
begin
  for n in 1..7 loop
    u := pg_temp.u(n);
    insert into auth.users (id, email, email_confirmed_at)
    values (u, 'w' || n || '@t.io', now());
    insert into identity.users (id, email, display_name, created_at)
    values (u, 'w' || n || '@t.io', 'W' || n, '2026-10-01');
    if n <= 6 then
      insert into competition.participants (id, season_id, user_id, joined_at)
      values (('c2310000-0000-4000-8000-00000000a00' || n)::uuid,
              'c2310000-0000-4000-8000-000000000010', u, '2026-11-02');
    end if;
  end loop;
end $$;

-- The prediction guards (after kickoff, hidden match) are not under test:
-- the predictions are seeded past them.
set local session_replication_role = replica;
insert into prediction.fixture_predictions
  (id, fixture_id, participant_id, home_goals, away_goals, is_double, submitted_at) values
  -- u1 fa, u2 fb, u3 fc, u4 only the hidden match, u5 fb, u6 only the test match
  ('c2310000-0000-4000-8000-00000000b001', 'c2310000-0000-4000-8000-0000000000f1',
   'c2310000-0000-4000-8000-00000000a001', 1, 0, false, '2026-11-01 10:00Z'),
  ('c2310000-0000-4000-8000-00000000b002', 'c2310000-0000-4000-8000-0000000000f2',
   'c2310000-0000-4000-8000-00000000a002', 1, 0, false, '2026-11-08 10:00Z'),
  ('c2310000-0000-4000-8000-00000000b003', 'c2310000-0000-4000-8000-0000000000f3',
   'c2310000-0000-4000-8000-00000000a003', 1, 0, false, '2026-11-08 10:00Z'),
  ('c2310000-0000-4000-8000-00000000b004', 'c2310000-0000-4000-8000-0000000000f4',
   'c2310000-0000-4000-8000-00000000a004', 1, 0, false, '2026-11-04 10:00Z'),
  ('c2310000-0000-4000-8000-00000000b005', 'c2310000-0000-4000-8000-0000000000f2',
   'c2310000-0000-4000-8000-00000000a005', 1, 0, false, '2026-11-08 10:00Z'),
  ('c2310000-0000-4000-8000-00000000b006', 'c2310000-0000-4000-8000-0000000000f5',
   'c2310000-0000-4000-8000-00000000a006', 1, 0, false, '2026-11-05 10:00Z');
set local session_replication_role = origin;

do $$
declare
  w1 date := '2026-11-02';
  w2 date := '2026-11-09';
begin
  -- ----- the week window, in Riyadh time -----
  perform pg_temp.check(competition.week_played(w1, pg_temp.u(1)),
    'Monday 00:30 Riyadh (Sunday 21:30 UTC) belongs to that Monday week');
  perform pg_temp.check(competition.week_played(w1, pg_temp.u(2)),
    'Sunday 23:30 Riyadh still belongs to the week that ends');
  perform pg_temp.check(not competition.week_played(w2, pg_temp.u(2)),
    'the Sunday match is not in the next week');
  perform pg_temp.check(competition.week_played(w2, pg_temp.u(3)),
    'the match after Monday 00:00 Riyadh opens the next week');
  perform pg_temp.check(not competition.week_played(w1, pg_temp.u(3)),
    'a player of the next week did not play this one');
  perform pg_temp.check(not competition.week_played(w1, pg_temp.u(4)),
    'a hidden match does not count as played');
  perform pg_temp.check(not competition.week_played(w1, pg_temp.u(6)),
    'a test match does not count as played');

  -- ----- the champion: what is refused -----
  -- The insert guard runs before the CHECK constraints. 2026-11-01 is a Sunday
  -- that player 1 played (fa kicks off Mon 00:30 Riyadh, inside its window),
  -- so the guard lets it through and only the Monday check can refuse it.
  -- A Tuesday no one played would be refused by the guard first.
  perform pg_temp.check(
    pg_temp.refused($q$
      insert into competition.week_champions
        (week_start, user_id, points, exact_count, decided_count, source, crowned_at, crowned_by)
      values ('2026-11-01', pg_temp.u(1), 9, 1, 3, 'auto', '2026-11-09 01:00Z', pg_temp.u(7))
    $q$, 'week_champions_monday'),
    'a week is named by its Monday');
  perform pg_temp.check(
    pg_temp.refused($q$
      insert into competition.week_champions
        (week_start, user_id, points, exact_count, decided_count, source, crowned_at, crowned_by)
      values ((date_trunc('week', now() at time zone 'Asia/Riyadh') + interval '14 days')::date,
              pg_temp.u(1), 9, 1, 3, 'auto', now(), pg_temp.u(7))
    $q$, 'the week has not started'),
    'a week that has not started is not crowned');
  perform pg_temp.check(
    pg_temp.refused($q$
      insert into competition.week_champions
        (week_start, user_id, points, exact_count, decided_count, source, crowned_at, crowned_by)
      values ('2026-11-02', pg_temp.u(3), 9, 1, 3, 'auto', '2026-11-09 01:00Z', pg_temp.u(7))
    $q$, 'did not play this week'),
    'a player of another week cannot be champion');
  perform pg_temp.check(
    pg_temp.refused($q$
      insert into competition.week_champions
        (week_start, user_id, points, exact_count, decided_count, source, crowned_at, crowned_by)
      values ('2026-11-02', pg_temp.u(4), 9, 1, 3, 'auto', '2026-11-09 01:00Z', pg_temp.u(7))
    $q$, 'did not play this week'),
    'a player of a hidden match only did not play');
  perform pg_temp.check(
    pg_temp.refused($q$
      insert into competition.week_champions
        (week_start, user_id, points, exact_count, decided_count, source, reason, crowned_at, crowned_by)
      values ('2026-11-02', pg_temp.u(1), 9, 1, 3, 'auto', 'why', '2026-11-09 01:00Z', pg_temp.u(7))
    $q$, 'week_champions_reason_check'),
    'an automatic crowning carries no reason');
  perform pg_temp.check(
    pg_temp.refused($q$
      insert into competition.week_champions
        (week_start, user_id, points, exact_count, decided_count, source, crowned_at, crowned_by)
      values ('2026-11-02', pg_temp.u(1), 9, 1, 3, 'owner', '2026-11-09 01:00Z', pg_temp.u(7))
    $q$, 'week_champions_reason_check'),
    'an owner crowning needs a reason');
  perform pg_temp.check(
    pg_temp.refused($q$
      insert into competition.week_champions
        (week_start, user_id, points, exact_count, decided_count, source, reason, crowned_at, crowned_by)
      values ('2026-11-02', pg_temp.u(1), 9, 1, 3, 'owner', '   ', '2026-11-09 01:00Z', pg_temp.u(7))
    $q$, 'week_champions_reason_check'),
    'a blank reason is no reason');
  perform pg_temp.check(
    pg_temp.refused($q$
      insert into competition.week_champions
        (week_start, user_id, points, exact_count, decided_count, source, crowned_at, crowned_by,
         superseded_at, superseded_by)
      values ('2026-11-02', pg_temp.u(1), 9, 1, 3, 'auto', '2026-11-09 01:00Z', pg_temp.u(7),
              '2026-11-09 02:00Z', pg_temp.u(7))
    $q$, 'never born superseded'),
    'a crowning is born active');
  perform pg_temp.check(
    pg_temp.refused($q$
      insert into competition.week_podium
        (week_start, place, user_id, points, exact_count, decided_count, set_at, set_by)
      values ('2026-11-09', 2, pg_temp.u(3), 5, 0, 2, '2026-11-16 01:00Z', pg_temp.u(7))
    $q$, 'the week is not crowned'),
    'no podium before the crowning');

  -- ----- the automatic crowning of week 1 -----
  insert into competition.week_champions
    (week_start, user_id, points, exact_count, decided_count, source, crowned_at, crowned_by)
  values ('2026-11-02', pg_temp.u(1), 9, 1, 3, 'auto', '2026-11-09 01:00Z', pg_temp.u(7));
  perform pg_temp.check(
    (select count(*) from competition.week_champions
      where week_start = w1 and superseded_at is null and source = 'auto') = 1,
    'a week is crowned by the server as the owner seat, without a reason');

  perform pg_temp.check(
    pg_temp.refused($q$
      insert into competition.week_champions
        (week_start, user_id, points, exact_count, decided_count, source, reason, crowned_at, crowned_by)
      values ('2026-11-02', pg_temp.u(2), 9, 1, 3, 'owner', 'why', '2026-11-09 02:00Z', pg_temp.u(7))
    $q$, 'already has a champion'),
    'never a second active champion in one week');

  perform pg_temp.check(
    pg_temp.refused($q$
      update competition.week_champions set points = 99
      where week_start = '2026-11-02' and superseded_at is null
    $q$, 'only the picture may change'),
    'the frozen figures never change');
  perform pg_temp.check(
    pg_temp.refused($q$
      update competition.week_champions set source = 'owner', reason = 'why'
      where week_start = '2026-11-02' and superseded_at is null
    $q$, 'only the picture may change'),
    'a crowning cannot be turned into an owner crowning by editing it');
  perform pg_temp.check(
    pg_temp.refused($q$
      delete from competition.week_champions where week_start = '2026-11-02'
    $q$, 'never deleted'),
    'a crowning is never deleted');

  -- ----- the picture of an active champion -----
  update competition.week_champions
  set photo_bytes = '\x89504e47'::bytea,
      photo_mime = 'image/png',
      photo_updated_at = '2026-11-09 01:05Z'
  where week_start = w1 and superseded_at is null;
  perform pg_temp.check(
    (select photo_mime from competition.week_champions
      where week_start = w1 and superseded_at is null) = 'image/png',
    'the picture can be set on an active crowning');
  perform pg_temp.check(
    pg_temp.refused($q$
      update competition.week_champions
      set photo_bytes = '\x00'::bytea, photo_mime = 'image/gif', photo_updated_at = now()
      where week_start = '2026-11-02' and superseded_at is null
    $q$, 'week_champions_photo_consistent'),
    'only JPEG, PNG or WEBP');
  perform pg_temp.check(
    pg_temp.refused($q$
      update competition.week_champions
      set photo_bytes = '\x00'::bytea, photo_mime = null, photo_updated_at = now()
      where week_start = '2026-11-02' and superseded_at is null
    $q$, 'week_champions_photo_consistent'),
    'a picture carries its type');
  perform pg_temp.check(
    pg_temp.refused($q$
      update competition.week_champions
      set photo_bytes = '\x00'::bytea, photo_mime = 'image/png', photo_updated_at = null
      where week_start = '2026-11-02' and superseded_at is null
    $q$, 'week_champions_photo_consistent'),
    'a picture carries its time');

  -- ----- supersession has to be whole -----
  perform pg_temp.check(
    pg_temp.refused($q$
      update competition.week_champions
      set superseded_at = '2026-11-09 05:00Z'
      where week_start = '2026-11-02' and superseded_at is null
    $q$, 'week_champions_superseded_check'),
    'a supersession names who made it');
  perform pg_temp.check(
    pg_temp.refused($q$
      update competition.week_champions
      set superseded_at = '2026-11-09 00:00Z', superseded_by = pg_temp.u(7)
      where week_start = '2026-11-02' and superseded_at is null
    $q$, 'week_champions_superseded_check'),
    'a crowning is not superseded before it was made');

  -- ----- the owner replaces the crowning: the old row is archived -----
  update competition.week_champions
  set superseded_at = '2026-11-09 06:00Z', superseded_by = pg_temp.u(7)
  where week_start = w1 and superseded_at is null;
  insert into competition.week_champions
    (week_start, user_id, points, exact_count, decided_count, source, reason, crowned_at, crowned_by)
  values ('2026-11-02', pg_temp.u(2), 8, 1, 3, 'owner', 'result corrected by hand',
          '2026-11-09 06:00Z', pg_temp.u(7));
  perform pg_temp.check(
    (select count(*) from competition.week_champions where week_start = w1) = 2
    and (select count(*) from competition.week_champions
          where week_start = w1 and superseded_at is null) = 1
    and (select user_id from competition.week_champions
          where week_start = w1 and superseded_at is null) = pg_temp.u(2),
    'the replacement leaves the old row archived and one active champion');

  perform pg_temp.check(
    pg_temp.refused($q$
      update competition.week_champions
      set photo_bytes = '\x89504e47'::bytea, photo_mime = 'image/png', photo_updated_at = now()
      where week_start = '2026-11-02' and user_id = pg_temp.u(1)
    $q$, 'is final'),
    'a superseded crowning is final, even its picture');
  perform pg_temp.check(
    pg_temp.refused($q$
      update competition.week_champions
      set superseded_at = null, superseded_by = null
      where week_start = '2026-11-02' and user_id = pg_temp.u(1)
    $q$, 'is final'),
    'a supersession is never undone');
  perform pg_temp.check(
    pg_temp.refused($q$
      delete from competition.week_champions
      where week_start = '2026-11-02' and user_id = pg_temp.u(1)
    $q$, 'never deleted'),
    'an archived crowning is never deleted');

  -- ----- the podium of week 1 (champion: u2; u1 is the archived one) -----
  insert into competition.week_podium
    (week_start, place, user_id, points, exact_count, decided_count, set_at, set_by)
  values ('2026-11-02', 2, pg_temp.u(1), 7, 1, 3, '2026-11-09 07:00Z', pg_temp.u(7));
  perform pg_temp.check(
    (select count(*) from competition.week_podium
      where week_start = w1 and superseded_at is null) = 1,
    'a superseded champion may stand on the podium');

  perform pg_temp.check(
    pg_temp.refused($q$
      insert into competition.week_podium
        (week_start, place, user_id, points, exact_count, decided_count, set_at, set_by)
      values ('2026-11-02', 3, pg_temp.u(2), 5, 0, 2, '2026-11-09 07:00Z', pg_temp.u(7))
    $q$, 'a champion is not on the podium'),
    'the active champion is not on the podium');
  perform pg_temp.check(
    pg_temp.refused($q$
      insert into competition.week_podium
        (week_start, place, user_id, points, exact_count, decided_count, set_at, set_by)
      values ('2026-11-02', 3, pg_temp.u(3), 5, 0, 2, '2026-11-09 07:00Z', pg_temp.u(7))
    $q$, 'did not play this week'),
    'a player of another week is not on the podium');
  perform pg_temp.check(
    pg_temp.refused($q$
      insert into competition.week_podium
        (week_start, place, user_id, points, exact_count, decided_count, set_at, set_by)
      values ('2026-11-02', 4, pg_temp.u(5), 5, 0, 2, '2026-11-09 07:00Z', pg_temp.u(7))
    $q$, 'week_podium_place_range'),
    'only second and third places');
  perform pg_temp.check(
    pg_temp.refused($q$
      insert into competition.week_podium
        (week_start, place, user_id, points, exact_count, decided_count, set_at, set_by)
      values ('2026-11-02', 2, pg_temp.u(5), 5, 0, 2, '2026-11-09 07:00Z', pg_temp.u(7))
    $q$, 'week_podium_place_active_idx'),
    'one active player per place');
  perform pg_temp.check(
    pg_temp.refused($q$
      insert into competition.week_podium
        (week_start, place, user_id, points, exact_count, decided_count, set_at, set_by)
      values ('2026-11-02', 3, pg_temp.u(1), 5, 0, 2, '2026-11-09 07:00Z', pg_temp.u(7))
    $q$, 'week_podium_user_active_idx'),
    'one active place per player');

  insert into competition.week_podium
    (week_start, place, user_id, points, exact_count, decided_count, set_at, set_by)
  values ('2026-11-02', 3, pg_temp.u(5), 5, 0, 2, '2026-11-09 07:00Z', pg_temp.u(7));

  perform pg_temp.check(
    pg_temp.refused($q$
      update competition.week_podium set points = 99
      where week_start = '2026-11-02' and place = 3 and superseded_at is null
    $q$, 'only the picture may change'),
    'the frozen podium figures never change');
  perform pg_temp.check(
    pg_temp.refused($q$
      delete from competition.week_podium where week_start = '2026-11-02'
    $q$, 'never deleted'),
    'a podium place is never deleted');
  update competition.week_podium
  set photo_bytes = '\x89504e47'::bytea,
      photo_mime = 'image/png',
      photo_updated_at = '2026-11-09 07:05Z'
  where week_start = w1 and place = 3 and superseded_at is null;
  perform pg_temp.check(
    (select photo_mime from competition.week_podium
      where week_start = w1 and place = 3) = 'image/png',
    'the picture of an active place can be set');

  -- ----- a champion who stands on the active podium needs the place freed -----
  update competition.week_champions
  set superseded_at = '2026-11-10 00:00Z', superseded_by = pg_temp.u(7)
  where week_start = w1 and superseded_at is null;
  perform pg_temp.check(
    pg_temp.refused($q$
      insert into competition.week_champions
        (week_start, user_id, points, exact_count, decided_count, source, reason, crowned_at, crowned_by)
      values ('2026-11-02', pg_temp.u(5), 6, 0, 2, 'owner', 'second replacement',
              '2026-11-10 00:00Z', pg_temp.u(7))
    $q$, 'the player is on the week podium'),
    'a player on the active podium is not crowned until that place is superseded');
  update competition.week_podium
  set superseded_at = '2026-11-10 00:00Z', superseded_by = pg_temp.u(7)
  where week_start = w1 and place = 3 and superseded_at is null;
  perform pg_temp.check(
    pg_temp.refused($q$
      update competition.week_podium set points = 1
      where week_start = '2026-11-02' and place = 3 and superseded_by is not null
    $q$, 'is final'),
    'a superseded place is final');
  insert into competition.week_champions
    (week_start, user_id, points, exact_count, decided_count, source, reason, crowned_at, crowned_by)
  values ('2026-11-02', pg_temp.u(5), 6, 0, 2, 'owner', 'second replacement',
          '2026-11-10 00:00Z', pg_temp.u(7));
  perform pg_temp.check(
    (select count(*) from competition.week_champions where week_start = w1) = 3
    and (select count(*) from competition.week_champions
          where week_start = w1 and superseded_at is null) = 1,
    'three crownings kept, one active');

  -- ----- the next week is its own -----
  insert into competition.week_champions
    (week_start, user_id, points, exact_count, decided_count, source, crowned_at, crowned_by)
  values ('2026-11-09', pg_temp.u(3), 4, 0, 1, 'auto', '2026-11-16 01:00Z', pg_temp.u(7));
  perform pg_temp.check(
    (select count(*) from competition.week_champions
      where week_start = w2 and superseded_at is null) = 1,
    'each week has its own champion');

  -- ----- the notices -----
  insert into competition.week_crown_notices (week_start, kind, signature) values
    ('2026-11-02', 'crowned', 'a'), ('2026-11-02', 'tie', 'a'),
    ('2026-11-02', 'changed', 'a'), ('2026-11-02', 'empty', 'a'),
    ('2026-11-02', 'held', 'a');
  perform pg_temp.check(
    (select count(*) from competition.week_crown_notices) = 5,
    'the five kinds of notice');
  perform pg_temp.check(
    pg_temp.refused($q$
      insert into competition.week_crown_notices (week_start, kind, signature)
      values ('2026-11-02', 'bogus', 'a')
    $q$, 'week_crown_notices_kind_check'),
    'no other kind of notice');
  perform pg_temp.check(
    pg_temp.refused($q$
      insert into competition.week_crown_notices (week_start, kind, signature)
      values ('2026-11-02', 'crowned', 'a')
    $q$, 'week_crown_notices_pkey'),
    'each thing is told once');
  perform pg_temp.check(
    pg_temp.refused($q$
      insert into competition.week_crown_notices (week_start, kind, signature)
      values ('2026-11-02', 'crowned', '')
    $q$, 'week_crown_notices_signature_check'),
    'a notice has a signature');
  perform pg_temp.check(
    pg_temp.refused($q$
      insert into competition.week_crown_notices (week_start, kind, signature)
      values ('2026-11-04', 'crowned', 'a')
    $q$, 'week_crown_notices_monday'),
    'a notice names a Monday');

  -- ----- the owner's switch -----
  perform pg_temp.check(
    (select is_on from ops.owner_switches where switch_key = 'week_crowning') is true,
    'the week crowning switch exists and is on');
  perform pg_temp.check(
    (select count(*) from ops.owner_switches
      where switch_key in ('crowning', 'predictions', 'chat',
                           'h2h_rounds', 'h2h_cup', 'h2h_cup_crowning')) = 6,
    'every earlier switch is still there');
  perform pg_temp.check(
    pg_temp.refused($q$
      insert into ops.owner_switches (switch_key, is_on) values ('nonsense', true)
    $q$, 'owner_switches_key_check'),
    'no other switch key');

  -- ----- server-only -----
  perform pg_temp.check(
    not has_table_privilege('authenticated', 'competition.week_champions', 'select')
    and not has_table_privilege('authenticated', 'competition.week_podium', 'select')
    and not has_table_privilege('authenticated', 'competition.week_crown_notices', 'select')
    and not has_table_privilege('anon', 'competition.week_champions', 'select'),
    'server-only: the app roles cannot read the tables');
  perform pg_temp.check(
    not has_function_privilege('authenticated', 'competition.week_played(date, uuid)', 'execute'),
    'server-only: the app roles cannot run week_played');
end $$;

rollback;
