-- egr09: read only. The old and the new scoresSql over every group of the
-- latest month that has a locked round. Required: missing = 0, extra = 0.
WITH lg AS (
  SELECT id
  FROM gamification.h2h_leagues
  WHERE month_start = (
    SELECT max(r.month_start)
    FROM gamification.h2h_rounds r
    JOIN gamification.h2h_round_locks k ON k.round_id = r.id
  )
),
old_rows AS (
  SELECT lg.id AS league_id, q.*
  FROM lg CROSS JOIN LATERAL (
WITH members AS (
  SELECT x.user_id
  FROM (
    SELECT m.user_id
    FROM gamification.h2h_league_members m
    WHERE m.league_id = lg.id
    UNION
    SELECT mv.in_user
    FROM gamification.h2h_seat_moves mv
    WHERE mv.elite_league_id = lg.id
    UNION
    SELECT mv.out_user
    FROM gamification.h2h_seat_moves mv
    WHERE mv.extra_league_id = lg.id
    UNION
    SELECT ws.user_id
    FROM gamification.h2h_waiting_seats ws
    WHERE ws.league_id = lg.id
    UNION
    SELECT f.in_user
    FROM gamification.h2h_vacancy_fills f
    JOIN gamification.h2h_seat_vacancies v ON v.id = f.vacancy_id
    WHERE v.league_id = lg.id
    UNION
    SELECT ls.user_id
    FROM gamification.h2h_late_seats ls
    WHERE ls.league_id = lg.id
  ) x
  JOIN identity.users u ON u.id = x.user_id AND u.status <> 'suspended' AND u.hidden_at IS NULL
),
rounds AS (
  SELECT r.id, r.round_no, r.day
  FROM gamification.h2h_leagues l
  JOIN gamification.h2h_rounds r ON r.month_start = l.month_start
  JOIN gamification.h2h_round_locks k ON k.round_id = r.id
  WHERE l.id = lg.id
),
valid AS (
  SELECT rd.round_no, rf.fixture_id
  FROM rounds rd
  JOIN gamification.h2h_round_fixtures rf ON rf.round_id = rd.id
  JOIN competition.fixture_schedules fs ON fs.fixture_id = rf.fixture_id
  LEFT JOIN scoring.fixture_results rr ON rr.fixture_id = rf.fixture_id
  WHERE fs.hidden_at IS NULL
    AND NOT fs.is_test
    AND (fs.kickoff_at AT TIME ZONE 'Asia/Riyadh')::date = rd.day
    AND (rr.created_at < ((rd.day + 2)::timestamp AT TIME ZONE 'Asia/Riyadh')
         OR now() < ((rd.day + 2)::timestamp AT TIME ZONE 'Asia/Riyadh'))
)
SELECT mb.user_id::text                                     AS user_id,
       v.round_no                                           AS round_no,
       COALESCE(sum(s.points), 0)::integer                  AS points,
       count(s.fixture_id) FILTER (
         WHERE s.grade = 'exact_scoreline')::integer        AS exact_count,
       count(fp.id)::integer                                AS predicted_count
FROM members mb
JOIN competition.participants p ON p.user_id = mb.user_id
JOIN competition.season_fixtures sf ON sf.season_id = p.season_id
JOIN valid v ON v.fixture_id = sf.fixture_id
LEFT JOIN prediction.fixture_predictions fp
  ON fp.fixture_id = v.fixture_id AND fp.participant_id = p.id
LEFT JOIN scoring.fixture_scores s
  ON s.fixture_id = v.fixture_id AND s.participant_id = p.id
GROUP BY mb.user_id, v.round_no
HAVING count(fp.id) > 0
ORDER BY v.round_no, mb.user_id
  ) q
),
new_rows AS (
  SELECT lg.id AS league_id, q.*
  FROM lg CROSS JOIN LATERAL (
WITH members AS (
  SELECT x.user_id
  FROM (
    SELECT m.user_id
    FROM gamification.h2h_league_members m
    WHERE m.league_id = lg.id
    UNION
    SELECT mv.in_user
    FROM gamification.h2h_seat_moves mv
    WHERE mv.elite_league_id = lg.id
    UNION
    SELECT mv.out_user
    FROM gamification.h2h_seat_moves mv
    WHERE mv.extra_league_id = lg.id
    UNION
    SELECT ws.user_id
    FROM gamification.h2h_waiting_seats ws
    WHERE ws.league_id = lg.id
    UNION
    SELECT f.in_user
    FROM gamification.h2h_vacancy_fills f
    JOIN gamification.h2h_seat_vacancies v ON v.id = f.vacancy_id
    WHERE v.league_id = lg.id
    UNION
    SELECT ls.user_id
    FROM gamification.h2h_late_seats ls
    WHERE ls.league_id = lg.id
  ) x
  JOIN identity.users u ON u.id = x.user_id AND u.status <> 'suspended' AND u.hidden_at IS NULL
),
rounds AS (
  SELECT r.id, r.round_no, r.day
  FROM gamification.h2h_leagues l
  JOIN gamification.h2h_rounds r ON r.month_start = l.month_start
  JOIN gamification.h2h_round_locks k ON k.round_id = r.id
  WHERE l.id = lg.id
),
valid AS (
  SELECT rd.round_no, rf.fixture_id
  FROM rounds rd
  JOIN gamification.h2h_round_fixtures rf ON rf.round_id = rd.id
  JOIN competition.fixture_schedules fs ON fs.fixture_id = rf.fixture_id
  LEFT JOIN scoring.fixture_results rr ON rr.fixture_id = rf.fixture_id
  WHERE fs.hidden_at IS NULL
    AND NOT fs.is_test
    AND (fs.kickoff_at AT TIME ZONE 'Asia/Riyadh')::date = rd.day
    AND (rr.created_at < ((rd.day + 2)::timestamp AT TIME ZONE 'Asia/Riyadh')
         OR now() < ((rd.day + 2)::timestamp AT TIME ZONE 'Asia/Riyadh'))
),
per_round AS (
  SELECT mb.user_id,
         v.round_no,
         COALESCE(sum(s.points), 0)::integer AS points,
         count(s.fixture_id) FILTER (
           WHERE s.grade = 'exact_scoreline')::integer AS exact_count,
         count(fp.id)::integer AS predicted_count
  FROM members mb
  JOIN competition.participants p ON p.user_id = mb.user_id
  JOIN competition.season_fixtures sf ON sf.season_id = p.season_id
  JOIN valid v ON v.fixture_id = sf.fixture_id
  LEFT JOIN prediction.fixture_predictions fp
    ON fp.fixture_id = v.fixture_id AND fp.participant_id = p.id
  LEFT JOIN scoring.fixture_scores s
    ON s.fixture_id = v.fixture_id AND s.participant_id = p.id
  GROUP BY mb.user_id, v.round_no
  HAVING count(fp.id) > 0
)
SELECT pr.user_id::text AS user_id,
       string_agg(
         concat_ws(':', pr.round_no, pr.points,
                   pr.exact_count, pr.predicted_count),
         ',' ORDER BY pr.round_no
       ) AS rounds
FROM per_round pr
GROUP BY pr.user_id
  ) q
),
unpacked AS (
  SELECT n.league_id,
         n.user_id,
         split_part(x, ':', 1)::integer AS round_no,
         split_part(x, ':', 2)::integer AS points,
         split_part(x, ':', 3)::integer AS exact_count,
         split_part(x, ':', 4)::integer AS predicted_count
  FROM new_rows n
  CROSS JOIN LATERAL unnest(string_to_array(n.rounds, ',')) AS x
)
SELECT
  (SELECT count(*) FROM lg)       AS leagues,
  (SELECT count(*) FROM old_rows) AS old_rows,
  (SELECT count(*) FROM new_rows) AS new_rows,
  (SELECT count(*) FROM (
     SELECT * FROM old_rows EXCEPT ALL SELECT * FROM unpacked) a) AS missing,
  (SELECT count(*) FROM (
     SELECT * FROM unpacked EXCEPT ALL SELECT * FROM old_rows) b) AS extra,
  (SELECT round(count(*) * 79 / 1024.0, 1) FROM old_rows) AS old_kb,
  (SELECT round(sum(51 + octet_length(rounds)) / 1024.0, 1)
     FROM new_rows) AS new_kb;
