-- Migration 0229 (a late seat in a group that plays, script 388) and the
-- statements its adapters run: PostgresH2hNewcomerStore (who joins, the
-- seat he takes, how, and the late seat), PostgresH2hSheetReader.membersSql
-- and PostgresH2hLeagueStore.seatSql. The PREPARE statements are the
-- adapters' SQL constants, text for text, with @name::type turned into
-- $n::type. Then the owner's freeze and unfreeze. Rolled back at the end.
\set ON_ERROR_STOP on
\set freeze_sql `sed -e '/^begin;$/d' -e '/^commit;$/d' supabase/queries/h2h_newcomers_freeze.sql`
\set unfreeze_sql `sed -e '/^begin;$/d' -e '/^commit;$/d' supabase/queries/h2h_newcomers_unfreeze.sql`
begin;

create function pg_temp.check(ok boolean, label text) returns void
language plpgsql as $$
begin
  if ok is not true then
    raise exception 'FAILED: %', label;
  end if;
  raise notice 'ok - %', label;
end $$;

-- A statement that must be refused with constraint [name] (any refusal
-- when [name] is null).
create function pg_temp.refused(stmt text, name text, label text)
returns void language plpgsql as $$
declare
  v_name text;
begin
  begin
    execute stmt;
  exception when others then
    get stacked diagnostics v_name = constraint_name;
    perform pg_temp.check(name is null or v_name = name, label || ' (' || coalesce(v_name, sqlerrm) || ')');
    return;
  end;
  raise exception 'FAILED: % (not refused)', label;
end $$;

-- Ids: player NN is 00000000-0229-4000-8229-0000000000NN; group XX is
-- c2290000-0000-4000-8000-0000000000XX.
create function pg_temp.u(n integer) returns uuid language sql immutable as $$
  select ('00000000-0229-4000-8229-0000000000' || lpad(n::text, 2, '0'))::uuid
$$;
create function pg_temp.g(x text) returns uuid language sql immutable as $$
  select ('c2290000-0000-4000-8000-0000000000' || x)::uuid
$$;

-- PostgresH2hLeagueStore.insertGroupSql
PREPARE league_insert_group(uuid, date, smallint, smallint, smallint) AS
INSERT INTO gamification.h2h_leagues
  (id, month_start, division, group_index, capacity)
VALUES ($1::uuid, $2::date, $3::smallint,
        $4::smallint, $5::smallint);

-- PostgresH2hLeagueStore.insertSeatSql
PREPARE league_insert_seat(uuid, date, uuid, smallint) AS
INSERT INTO gamification.h2h_league_members
  (league_id, month_start, user_id, slot)
VALUES ($1::uuid, $2::date, $3::uuid, $4::smallint);

-- PostgresH2hLeagueStore.seatSql
PREPARE league_seat(uuid, date) AS
WITH held AS (
  SELECT m.league_id, m.slot, m.joined_at, 1 AS from_round
  FROM gamification.h2h_league_members m
  WHERE m.user_id = $1::uuid
    AND m.month_start = $2::date
  UNION ALL
  SELECT mv.elite_league_id, mv.elite_slot, mv.created_at, mv.from_round
  FROM gamification.h2h_seat_moves mv
  WHERE mv.in_user = $1::uuid
    AND mv.month_start = $2::date
  UNION ALL
  SELECT mv.extra_league_id, mv.extra_slot, mv.created_at, mv.from_round
  FROM gamification.h2h_seat_moves mv
  WHERE mv.out_user = $1::uuid
    AND mv.month_start = $2::date
  UNION ALL
  SELECT NULL::uuid, NULL::smallint, v.created_at, v.from_round
  FROM gamification.h2h_seat_vacancies v
  WHERE v.out_user = $1::uuid
    AND v.month_start = $2::date
  UNION ALL
  SELECT v.league_id, v.slot, f.created_at, f.from_round
  FROM gamification.h2h_vacancy_fills f
  JOIN gamification.h2h_seat_vacancies v ON v.id = f.vacancy_id
  WHERE f.in_user = $1::uuid
    AND f.month_start = $2::date
  UNION ALL
  SELECT ws.league_id, ws.slot, ws.created_at, 1
  FROM gamification.h2h_waiting_seats ws
  WHERE ws.user_id = $1::uuid
    AND ws.month_start = $2::date
  UNION ALL
  SELECT ls.league_id, ls.slot, ls.created_at, ls.from_round
  FROM gamification.h2h_late_seats ls
  WHERE ls.user_id = $1::uuid
    AND ls.month_start = $2::date
),
seat AS (
  SELECT * FROM held
  ORDER BY CASE WHEN $2::date < DATE '2026-12-01' THEN from_round
                ELSE 0 END DESC,
           joined_at DESC,
           from_round DESC
  LIMIT 1
)
SELECT s.league_id::text AS league_id,
       l.division        AS division,
       l.group_index     AS group_index,
       s.slot            AS slot,
       l.capacity        AS capacity,
       s.joined_at       AS joined_at,
       mo.is_pilot       AS is_pilot,
       (SELECT count(*)
          FROM gamification.h2h_leagues l2
         WHERE l2.month_start = l.month_start
           AND l2.division = l.division)::integer AS division_groups
FROM seat s
JOIN gamification.h2h_leagues l ON l.id = s.league_id
JOIN gamification.h2h_months mo ON mo.month_start = l.month_start;

-- PostgresH2hNewcomerStore.newcomersSql
PREPARE nc_newcomers(date) AS
SELECT p.user_id::text AS user_id, min(fp.submitted_at) AS first_at
FROM gamification.h2h_months mo
JOIN competition.fixture_schedules fs
  ON fs.kickoff_at >= mo.drawn_at
JOIN prediction.fixture_predictions fp
  ON fp.fixture_id = fs.fixture_id AND fp.submitted_at >= mo.drawn_at
JOIN competition.participants p ON p.id = fp.participant_id
JOIN identity.users u
  ON u.id = p.user_id AND u.status <> 'suspended' AND u.hidden_at IS NULL
WHERE mo.month_start = $1::date
  AND NOT mo.is_pilot
  AND fs.hidden_at IS NULL
  AND NOT fs.is_test
  AND NOT EXISTS (
    SELECT 1 FROM gamification.h2h_waiting_seats ws
    WHERE ws.month_start = mo.month_start AND ws.user_id = p.user_id
  )
  AND (
    (
      NOT EXISTS (
        SELECT 1 FROM gamification.h2h_league_members m
        WHERE m.month_start = mo.month_start AND m.user_id = p.user_id
      )
      AND NOT EXISTS (
        SELECT 1 FROM gamification.h2h_late_seats ls
        WHERE ls.month_start = mo.month_start AND ls.user_id = p.user_id
      )
    )
    OR EXISTS (
      SELECT 1 FROM gamification.h2h_seat_vacancies v
      WHERE v.month_start = mo.month_start
        AND v.out_user = p.user_id
        AND fp.submitted_at > v.created_at
        AND NOT EXISTS (
          SELECT 1 FROM gamification.h2h_late_seats ls
          WHERE ls.month_start = v.month_start
            AND ls.user_id = v.out_user
            AND ls.created_at > v.created_at
        )
    )
  )
GROUP BY p.user_id
ORDER BY min(fp.submitted_at), p.user_id;

-- PostgresH2hNewcomerStore.openSeatSql
PREPARE nc_open_seat(date, uuid) AS
WITH history AS (
  SELECT m.league_id
  FROM gamification.h2h_league_members m
  WHERE m.month_start = $1::date AND m.user_id = $2::uuid
  UNION
  SELECT ls.league_id
  FROM gamification.h2h_late_seats ls
  WHERE ls.month_start = $1::date AND ls.user_id = $2::uuid
  UNION
  SELECT unnest(ARRAY[mv.elite_league_id, mv.extra_league_id])
  FROM gamification.h2h_seat_moves mv
  WHERE mv.month_start = $1::date
    AND $2::uuid IN (mv.in_user, mv.out_user)
  UNION
  SELECT ws.league_id
  FROM gamification.h2h_waiting_seats ws
  WHERE ws.month_start = $1::date AND ws.user_id = $2::uuid
  UNION
  SELECT v.league_id
  FROM gamification.h2h_vacancy_fills f
  JOIN gamification.h2h_seat_vacancies v ON v.id = f.vacancy_id
  WHERE f.month_start = $1::date AND f.in_user = $2::uuid
),
playing AS (
  SELECT l.id, l.division, l.group_index, l.capacity
  FROM gamification.h2h_leagues l
  WHERE l.month_start = $1::date
    AND NOT EXISTS (
      SELECT 1 FROM gamification.h2h_waiting_groups w
      WHERE w.league_id = l.id
    )
    AND l.id NOT IN (SELECT h.league_id FROM history h)
),
seats AS (
  SELECT v.league_id, v.slot, 0 AS kind, v.created_at AS at,
         0 AS group_index
  FROM gamification.h2h_seat_vacancies v
  JOIN playing g ON g.id = v.league_id
  WHERE v.month_start = $1::date
  UNION ALL
  SELECT g.id, s.n::smallint, 1, NULL::timestamptz, g.group_index
  FROM playing g
  CROSS JOIN LATERAL generate_series(0, g.capacity - 1) AS s(n)
  WHERE g.division = 2
)
SELECT s.league_id::text AS league_id, s.slot AS slot
FROM seats s
WHERE gamification.h2h_seat_holder(s.league_id, s.slot::smallint) IS NULL
ORDER BY s.kind, s.at, s.group_index DESC, s.slot
LIMIT 1;

-- PostgresH2hNewcomerStore.lateKindSql
PREPARE nc_late_kind(date, uuid, uuid, smallint) AS
SELECT EXISTS (
         SELECT 1 FROM gamification.h2h_seat_vacancies v
         WHERE v.month_start = $1::date AND v.out_user = $2::uuid
       ) AS is_return,
       EXISTS (
         SELECT 1 FROM gamification.h2h_league_members m
         WHERE m.league_id = $3::uuid AND m.slot = $4::smallint
       ) AS slot_used;

-- PostgresH2hNewcomerStore.lateSeatSql
PREPARE nc_late_seat(date, uuid, smallint, uuid, smallint, text) AS
INSERT INTO gamification.h2h_late_seats
  (id, month_start, league_id, slot, user_id, from_round, reason)
VALUES (gen_random_uuid(), $1::date, $2::uuid, $3::smallint,
        $4::uuid, $5::smallint, $6);

-- PostgresH2hControlStore.addLateSeatSql
PREPARE ctl_add_late_seat(date, uuid, smallint, uuid) AS
INSERT INTO gamification.h2h_late_seats
  (id, month_start, league_id, slot, user_id, from_round, reason)
SELECT gen_random_uuid(), $1::date, $2::uuid, $3::smallint,
       $4::uuid,
       (SELECT COALESCE(max(r.round_no), 0) + 1
          FROM gamification.h2h_rounds r
          JOIN gamification.h2h_round_locks k ON k.round_id = r.id
         WHERE r.month_start = $1::date)::smallint,
       'newcomer'
WHERE NOT EXISTS (
  SELECT 1 FROM gamification.h2h_waiting_groups w
  WHERE w.league_id = $2::uuid
);

-- PostgresH2hInactiveReader.inactiveSql
PREPARE inactive_list(timestamptz) AS
WITH month AS (
  SELECT max(mo.month_start) AS month_start
  FROM gamification.h2h_months mo
  WHERE NOT mo.is_pilot
),
absent AS (
  SELECT v.out_user AS user_id, max(v.created_at) AS left_at
  FROM gamification.h2h_seat_vacancies v
  JOIN month m ON m.month_start = v.month_start
  WHERE NOT EXISTS (
      SELECT 1 FROM gamification.h2h_late_seats ls
      WHERE ls.month_start = v.month_start
        AND ls.user_id = v.out_user
        AND ls.created_at > v.created_at
    )
    AND NOT EXISTS (
      SELECT 1 FROM gamification.h2h_vacancy_fills f
      WHERE f.month_start = v.month_start
        AND f.in_user = v.out_user
        AND f.created_at > v.created_at
    )
    AND NOT EXISTS (
      SELECT 1 FROM gamification.h2h_waiting_seats ws
      WHERE ws.month_start = v.month_start
        AND ws.user_id = v.out_user
        AND ws.created_at > v.created_at
    )
  GROUP BY v.out_user
)
SELECT u.id::text AS user_id,
       u.display_name AS display_name,
       'absent' AS kind,
       floor(extract(epoch FROM (
         $1::timestamptz - COALESCE(
           (SELECT max(fp.submitted_at)
              FROM competition.participants p
              JOIN prediction.fixture_predictions fp
                ON fp.participant_id = p.id
             WHERE p.user_id = a.user_id),
           a.left_at)
       )) / 86400)::integer AS days
FROM absent a
JOIN identity.users u
  ON u.id = a.user_id AND u.status <> 'suspended' AND u.hidden_at IS NULL
UNION ALL
SELECT u.id::text,
       u.display_name,
       'never_predicted',
       floor(extract(epoch FROM ($1::timestamptz - u.created_at))
             / 86400)::integer
FROM identity.users u
WHERE u.status <> 'suspended'
  AND u.hidden_at IS NULL
  AND u.created_at <= $1::timestamptz - interval '7 days'
  AND NOT EXISTS (
    SELECT 1
    FROM competition.participants p
    JOIN prediction.fixture_predictions fp ON fp.participant_id = p.id
    WHERE p.user_id = u.id
  )
ORDER BY kind, days DESC, user_id;

-- PostgresH2hSheetReader.membersSql
PREPARE sheet_members(uuid) AS
WITH seats AS (
  SELECT m.user_id, m.slot, m.joined_at, 1 AS from_round
  FROM gamification.h2h_league_members m
  WHERE m.league_id = $1::uuid
    AND NOT EXISTS (
      SELECT 1 FROM gamification.h2h_waiting_groups w0
      WHERE w0.league_id = m.league_id
    )
    AND NOT EXISTS (
      SELECT 1 FROM gamification.h2h_late_seats ls0
      WHERE ls0.league_id = m.league_id
        AND ls0.user_id = m.user_id
        AND ls0.slot = m.slot
    )
  UNION ALL
  SELECT ls.user_id, ls.slot, ls.created_at, ls.from_round
  FROM gamification.h2h_late_seats ls
  WHERE ls.league_id = $1::uuid
  UNION ALL
  SELECT h.user_id, h.slot, h.held_at, 1
  FROM gamification.h2h_waiting_groups w1
  CROSS JOIN LATERAL gamification.h2h_waiting_holders(w1.league_id) h
  WHERE w1.league_id = $1::uuid
  UNION ALL
  SELECT mv.in_user, mv.elite_slot, mv.created_at, mv.from_round
  FROM gamification.h2h_seat_moves mv
  WHERE mv.elite_league_id = $1::uuid
  UNION ALL
  SELECT mv.out_user, mv.extra_slot, mv.created_at, mv.from_round
  FROM gamification.h2h_seat_moves mv
  WHERE mv.extra_league_id = $1::uuid
  UNION ALL
  SELECT NULL::uuid, v.slot, v.created_at, v.from_round
  FROM gamification.h2h_seat_vacancies v
  WHERE v.league_id = $1::uuid
  UNION ALL
  SELECT f.in_user, v.slot, f.created_at, f.from_round
  FROM gamification.h2h_vacancy_fills f
  JOIN gamification.h2h_seat_vacancies v ON v.id = f.vacancy_id
  WHERE v.league_id = $1::uuid
),
held AS (
  SELECT s.user_id, s.slot, s.joined_at, s.from_round,
         lead(s.from_round) OVER (
           PARTITION BY s.slot ORDER BY s.from_round, s.joined_at
         ) - 1 AS until_round
  FROM seats s
),
gate AS (
  SELECT CASE WHEN w.league_id IS NULL THEN 1
              ELSE COALESCE(gs.from_round, 20)
         END AS first_round
  FROM (SELECT $1::uuid AS league_id) g
  LEFT JOIN gamification.h2h_waiting_groups w ON w.league_id = g.league_id
  LEFT JOIN gamification.h2h_group_starts gs ON gs.league_id = g.league_id
)
SELECT h.user_id::text AS user_id,
       h.slot          AS slot,
       h.joined_at     AS joined_at,
       GREATEST(h.from_round, gate.first_round) AS from_round,
       h.until_round   AS until_round
FROM held h
CROSS JOIN gate
JOIN identity.users u ON u.id = h.user_id AND u.status <> 'suspended' AND u.hidden_at IS NULL
ORDER BY h.slot, h.from_round;

-- A late seat as the adapter writes it: month, group, seat, player, round,
-- reason.
create function pg_temp.late(month text, league text, slot integer, player integer, from_round integer, reason text)
returns text language sql as $$
  select format('execute nc_late_seat(%L, %L, %s, %L, %s, %L)',
    month, pg_temp.g(league), slot, pg_temp.u(player), from_round, reason)
$$;

-- ---------------------------------------------------------------------------
-- The world, December 2098 (December rules): المجموعة 1 (e1) players 1..4,
-- 9 (e9) 11..14, 10 (e10) 21..23 the last that plays, and a waiting group
-- (ee) from before. Rounds 1 to 5 started. November 2026 beside it.
-- ---------------------------------------------------------------------------
insert into auth.users (id, email, email_confirmed_at)
select pg_temp.u(i), 'l' || i || '@t.io', now() from generate_series(1, 99) i;
insert into identity.users (id, email, display_name)
select pg_temp.u(i), 'l' || i || '@t.io', 'Late 229 ' || lpad(i::text, 2, '0')
from generate_series(1, 99) i;

insert into competition.competitions (id, name, format, visibility) values
  ('c2290000-0000-4000-8000-000000000001', 'Monthly', 'football_scoreline', 'public');
insert into competition.seasons (id, competition_id, label, start_at, end_at) values
  ('c2290000-0000-4000-8000-000000000010', 'c2290000-0000-4000-8000-000000000001',
   '12/2098', '2024-12-31 21:00Z', '2099-12-31 21:00Z');
insert into competition.participants (id, season_id, user_id, joined_at)
select ('c2290000-0000-4000-8000-0000000a' || lpad(i::text, 4, '0'))::uuid,
       'c2290000-0000-4000-8000-000000000010', pg_temp.u(i), '2025-01-01'
from generate_series(1, 99) i;
insert into competition.fixture_schedules (fixture_id, home_team, away_team, kickoff_at, is_test) values
  ('c2290000-0000-4000-8000-0000000000f1', 'A', 'B', '2099-01-02 18:00Z', false);
insert into competition.season_fixtures (season_id, fixture_id, display_order) values
  ('c2290000-0000-4000-8000-000000000010', 'c2290000-0000-4000-8000-0000000000f1', 1);

insert into gamification.h2h_months (month_start, is_pilot, seated_count, drawn_at)
values ('2026-11-01', false, 1, '2026-11-01 00:00Z'),
       ('2098-12-01', false, 11, '2025-01-01 00:00Z');

do $$
declare i integer;
begin
  execute format('execute league_insert_group(%L, %L, 1, 0, 20)', pg_temp.g('e1'), '2098-12-01');
  execute format('execute league_insert_group(%L, %L, 2, 0, 20)', pg_temp.g('e9'), '2098-12-01');
  execute format('execute league_insert_group(%L, %L, 2, 1, 20)', pg_temp.g('ea'), '2098-12-01');
  execute format('execute league_insert_group(%L, %L, 2, 2, 20)', pg_temp.g('ee'), '2098-12-01');
  execute format('execute league_insert_group(%L, %L, 2, 0, 20)', pg_temp.g('b1'), '2026-11-01');
  for i in 0..3 loop
    execute format('execute league_insert_seat(%L, %L, %L, %s)', pg_temp.g('e1'), '2098-12-01', pg_temp.u(1 + i), i);
    execute format('execute league_insert_seat(%L, %L, %L, %s)', pg_temp.g('e9'), '2098-12-01', pg_temp.u(11 + i), i);
  end loop;
  for i in 0..2 loop
    execute format('execute league_insert_seat(%L, %L, %L, %s)', pg_temp.g('ea'), '2098-12-01', pg_temp.u(21 + i), i);
  end loop;
  execute format('execute league_insert_seat(%L, %L, %L, 0)', pg_temp.g('b1'), '2026-11-01', pg_temp.u(91));
end $$;
insert into gamification.h2h_waiting_groups (league_id, month_start)
values (pg_temp.g('ee'), '2098-12-01');

insert into gamification.h2h_rounds (id, month_start, round_no, day, fixture_count)
select ('c2290000-0000-4000-8000-0000000001' || lpad(n::text, 2, '0'))::uuid,
       '2098-12-01', n, ('2098-12-01'::date + (n - 1)), 6
from generate_series(1, 9) n;
insert into gamification.h2h_round_locks (round_id, fixture_count)
select ('c2290000-0000-4000-8000-0000000001' || lpad(n::text, 2, '0'))::uuid, 6
from generate_series(1, 5) n;

-- ---------------------------------------------------------------------------
-- Where the next player sits
-- ---------------------------------------------------------------------------
create temp table open_41 as execute nc_open_seat('2098-12-01', pg_temp.u(41));
select pg_temp.check((select league_id::uuid = pg_temp.g('ea') and slot = 3 from open_41),
  'a new player: the lowest free seat of the last extra group that plays, not the waiting group');
create temp table open_21 as execute nc_open_seat('2098-12-01', pg_temp.u(21));
select pg_temp.check((select league_id::uuid = pg_temp.g('e9') and slot = 4 from open_21),
  'never a group he holds a seat in: the next extra group');

-- Player 21 misses three rounds and leaves his seat from round 6.
insert into gamification.h2h_seat_vacancies
  (id, month_start, league_id, slot, out_user, from_round, kind, absent_rounds)
values ('c2290000-0000-4000-8000-0000000000c1', '2098-12-01', pg_temp.g('ea'), 0,
        pg_temp.u(21), 6, 'absence', '[]');
create temp table open_41b as execute nc_open_seat('2098-12-01', pg_temp.u(41));
select pg_temp.check((select league_id::uuid = pg_temp.g('ea') and slot = 0 from open_41b),
  'a seat left for absence comes first');
create temp table open_21b as execute nc_open_seat('2098-12-01', pg_temp.u(21));
select pg_temp.check((select league_id::uuid = pg_temp.g('e9') and slot = 4 from open_21b),
  'not the seat he left: the group he left is not his again this month');

-- ---------------------------------------------------------------------------
-- Who joins: 21 after he left, 41 and 42 new; 3 holds a seat
-- ---------------------------------------------------------------------------
insert into prediction.fixture_predictions
  (id, fixture_id, participant_id, home_goals, away_goals, is_double, submitted_at)
select gen_random_uuid(), 'c2290000-0000-4000-8000-0000000000f1'::uuid,
       ('c2290000-0000-4000-8000-0000000a' || lpad(i::text, 4, '0'))::uuid, 1, 0, false,
       timestamptz '2099-01-01 10:00Z' + (i || ' minutes')::interval
from unnest(array[3, 21, 41, 42]) i;
create temp table joiners as execute nc_newcomers('2098-12-01');
select pg_temp.check(
  (select array_agg(right(user_id, 2) order by first_at) from joiners) = array['21', '41', '42'],
  'the returning player and the new ones, first prediction first');

-- ---------------------------------------------------------------------------
-- The guard
-- ---------------------------------------------------------------------------
select pg_temp.refused(pg_temp.late('2098-12-01', 'ea', 3, 41, 5, 'newcomer'),
  'h2h_late_seats_round_not_started', 'never from a round that has started');
select pg_temp.refused(pg_temp.late('2098-12-01', 'ea', 1, 41, 6, 'newcomer'),
  'h2h_late_seats_seat_free', 'never a seat someone holds');
select pg_temp.refused(pg_temp.late('2098-12-01', 'ee', 0, 41, 6, 'newcomer'),
  'h2h_late_seats_playing_only', 'never a waiting group');
select pg_temp.refused(pg_temp.late('2098-12-01', 'ea', 20, 41, 6, 'newcomer'),
  'h2h_late_seats_slot_in_capacity', 'never a seat outside the group');
select pg_temp.refused(pg_temp.late('2098-12-01', 'ea', 5, 2, 6, 'newcomer'),
  'h2h_late_seats_newcomer_unseated', 'a new player has no seat this month');
select pg_temp.refused(pg_temp.late('2098-12-01', 'ea', 5, 41, 6, 'return'),
  'h2h_late_seats_return_after_vacancy', 'a return follows a seat left for absence');
select pg_temp.refused(pg_temp.late('2098-12-01', 'ea', 0, 21, 6, 'return'),
  'h2h_late_seats_new_group', 'never back in a group he held a seat in');
select pg_temp.refused(pg_temp.late('2026-11-01', 'b1', 5, 41, 6, 'newcomer'),
  'h2h_late_seats_december_on', 'none before December 2026');
select pg_temp.refused(pg_temp.late('2098-12-01', 'b1', 5, 41, 6, 'newcomer'),
  'h2h_late_seats_month_matches', 'the month is the group''s');

-- ---------------------------------------------------------------------------
-- Seating, as the adapter does it
-- ---------------------------------------------------------------------------
-- 41 takes the seat 21 left: used before, so a late seat only.
create temp table kind_41 as execute nc_late_kind('2098-12-01', pg_temp.u(41), pg_temp.g('ea'), 0);
select pg_temp.check((select not is_return and slot_used from kind_41), 'seat 0: a new player on a seat used before');
do $$ begin execute pg_temp.late('2098-12-01', 'ea', 0, 41, 6, 'newcomer'); end $$;
-- 42 takes the next free seat: never used, so the late seat and the seat row.
create temp table open_42 as execute nc_open_seat('2098-12-01', pg_temp.u(42));
select pg_temp.check((select league_id::uuid = pg_temp.g('ea') and slot = 3 from open_42),
  'the seat 41 took is held: the next free one');
create temp table kind_42 as execute nc_late_kind('2098-12-01', pg_temp.u(42), pg_temp.g('ea'), 3);
select pg_temp.check((select not is_return and not slot_used from kind_42), 'seat 3: a new seat');
do $$
begin
  execute pg_temp.late('2098-12-01', 'ea', 3, 42, 7, 'newcomer');
  execute format('execute league_insert_seat(%L, %L, %L, 3)', pg_temp.g('ea'), '2098-12-01', pg_temp.u(42));
end $$;
-- 21 comes back, to another group.
create temp table kind_21 as execute nc_late_kind('2098-12-01', pg_temp.u(21), pg_temp.g('e9'), 4);
select pg_temp.check((select is_return and not slot_used from kind_21), 'a return, on a seat never used');
do $$ begin execute pg_temp.late('2098-12-01', 'e9', 4, 21, 6, 'return'); end $$;

select pg_temp.check(gamification.h2h_seat_holder(pg_temp.g('ea'), 0::smallint) = pg_temp.u(41)
  and gamification.h2h_seat_holder(pg_temp.g('ea'), 3::smallint) = pg_temp.u(42)
  and gamification.h2h_seat_holder(pg_temp.g('e9'), 4::smallint) = pg_temp.u(21),
  'the holders now');

create temp table again as execute nc_newcomers('2098-12-01');
select pg_temp.check((select count(*) from again) = 0, 'nobody is read twice');

select pg_temp.refused(pg_temp.late('2098-12-01', 'e9', 5, 41, 7, 'newcomer'),
  'h2h_late_seats_user_reason_uniq', 'one late seat a month as a new player');

-- ---------------------------------------------------------------------------
-- The readers
-- ---------------------------------------------------------------------------
create temp table ea_members as execute sheet_members(pg_temp.g('ea'));
select pg_temp.check(
  (select array_agg(right(user_id, 2) || ':' || slot || ':' || from_round || '-' || coalesce(until_round::text, '')
                    order by slot, from_round) from ea_members)
  = array['21:0:1-5', '41:0:6-', '22:1:1-', '23:2:1-', '42:3:7-'],
  'المجموعة 10: 21 until round 5, 41 from 6, 42 from 7 (his seat row read from his late seat)');
create temp table e9_members as execute sheet_members(pg_temp.g('e9'));
select pg_temp.check(
  (select from_round from e9_members where right(user_id, 2) = '21') = 6,
  'المجموعة 9: 21 from round 6');

create temp table seat_21 as execute league_seat(pg_temp.u(21), '2098-12-01');
create temp table seat_41 as execute league_seat(pg_temp.u(41), '2098-12-01');
create temp table seat_42 as execute league_seat(pg_temp.u(42), '2098-12-01');
select pg_temp.check(
  (select league_id::uuid = pg_temp.g('e9') and slot = 4 from seat_21)
  and (select league_id::uuid = pg_temp.g('ea') and slot = 0 from seat_41)
  and (select league_id::uuid = pg_temp.g('ea') and slot = 3 from seat_42),
  'each player''s seat now');

select pg_temp.check(
  (select count(*) from gamification.h2h_movements
    where kind = 'late_seat' and month_start = '2098-12-01') = 3,
  'the moves view reads the late seats');

select pg_temp.refused(
  format('update gamification.h2h_late_seats set from_round = 8 where user_id = %L', pg_temp.u(41)),
  null, 'append-only');

-- An admin's late seat (AdminH2hControls.addSeat): the late seat from the
-- first round not started, then the seat row; none in a waiting group.
do $$
begin
  execute format('execute ctl_add_late_seat(%L, %L, 6, %L)', '2098-12-01', pg_temp.g('e9'), pg_temp.u(44));
  execute format('execute league_insert_seat(%L, %L, %L, 6)', pg_temp.g('e9'), '2098-12-01', pg_temp.u(44));
  execute format('execute ctl_add_late_seat(%L, %L, 1, %L)', '2098-12-01', pg_temp.g('ee'), pg_temp.u(45));
end $$;
create temp table e9_after as execute sheet_members(pg_temp.g('e9'));
select pg_temp.check(
  (select from_round from e9_after where right(user_id, 2) = '44') = 6
  and not exists (select 1 from gamification.h2h_late_seats where user_id = pg_temp.u(45)),
  'an admin''s late seat is read from round 6; a waiting group writes none');

-- ---------------------------------------------------------------------------
-- The group of the absent and the registered who never predicted
-- ---------------------------------------------------------------------------
-- 22 last predicted three days ago and leaves his seat; 21 left and came
-- back; 98 registered ten days ago and never predicted; 97 four days ago.
insert into prediction.fixture_predictions
  (id, fixture_id, participant_id, home_goals, away_goals, is_double, submitted_at)
values (gen_random_uuid(), 'c2290000-0000-4000-8000-0000000000f1',
        'c2290000-0000-4000-8000-0000000a0022', 2, 2, false,
        now() - interval '3 days 1 hour');
insert into gamification.h2h_seat_vacancies
  (id, month_start, league_id, slot, out_user, from_round, kind, absent_rounds)
values ('c2290000-0000-4000-8000-0000000000c2', '2098-12-01', pg_temp.g('ea'), 1,
        pg_temp.u(22), 6, 'absence', '[]');
update identity.users set created_at = now() - interval '10 days' where id = pg_temp.u(98);
update identity.users set created_at = now() - interval '4 days' where id = pg_temp.u(97);
create temp table inactive as execute inactive_list(now());
select pg_temp.check(
  (select array_agg(right(user_id, 2) || ':' || kind || ':' || days order by kind, days desc, user_id)
     from inactive where user_id like '00000000-0229-%')
  = array['22:absent:3', '98:never_predicted:10'],
  'the absent who did not come back with his days since his last prediction, '
  'then who registered a week ago or more and never predicted');

-- ---------------------------------------------------------------------------
-- The owner's freeze and unfreeze
-- ---------------------------------------------------------------------------
:freeze_sql
select pg_temp.refused(pg_temp.late('2098-12-01', 'e9', 5, 43, 6, 'newcomer'),
  'h2h_newcomers_frozen', 'frozen: no late seat');
:unfreeze_sql
do $$ begin execute pg_temp.late('2098-12-01', 'e9', 5, 43, 6, 'newcomer'); end $$;
select pg_temp.check(gamification.h2h_seat_holder(pg_temp.g('e9'), 5::smallint) = pg_temp.u(43),
  'unfrozen: seated again');

select pg_temp.check(
  (select relrowsecurity from pg_class where oid = 'gamification.h2h_late_seats'::regclass),
  'row level security on');
select pg_temp.check(
  exists (select 1 from ops.applied_migrations where version = '0229_h2h_late_seats'),
  'the migration recorded itself');

rollback;
