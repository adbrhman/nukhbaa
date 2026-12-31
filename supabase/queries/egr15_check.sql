-- egr15b: packed reads (egr15) must return what the row reads return.
-- Read-only, one statement, counts only (no prediction leaves the database).
-- Supabase SQL Editor. Not during the month draw.
-- PASS: score_diff = 0, picks_diff = 0, score_rows > 0, pick_rows > 0.
with
users as (
  select distinct user_id from competition.participants
),
score_old as materialized (
  select u.user_id, s.participant_id, s.fixture_id, s.grade, s.points,
         s.result_home_goals, s.result_away_goals
  from users u
  cross join lateral scoring.my_fixture_scores(u.user_id) s
),
score_packed as materialized (
  select u.user_id, g.participant_id, g.grade, g.points, g.packed
  from users u
  cross join lateral (
    select participant_id, grade, points,
           string_agg(
             uuid_send(fixture_id)
               || int2send(coalesce(result_home_goals, -1)::int2)
               || int2send(coalesce(result_away_goals, -1)::int2),
             ''::bytea
           ) as packed
    from scoring.my_fixture_scores(u.user_id)
    group by participant_id, grade, points
  ) g
),
score_new as materialized (
  select p.user_id, p.participant_id,
         encode(substring(r.b from 1 for 16), 'hex')::uuid as fixture_id,
         p.grade, p.points,
         nullif((get_byte(r.b, 16) << 8) | get_byte(r.b, 17), 65535)
           as result_home_goals,
         nullif((get_byte(r.b, 18) << 8) | get_byte(r.b, 19), 65535)
           as result_away_goals
  from score_packed p
  cross join lateral generate_series(0, length(p.packed) / 20 - 1) as n(i)
  cross join lateral (
    select substring(p.packed from n.i * 20 + 1 for 20) as b
  ) r
),
pick_old as materialized (
  select p.user_id                  as user_id,
         fp.fixture_id              as fixture_id,
         fp.home_goals::integer     as home_goals,
         fp.away_goals::integer     as away_goals,
         fp.is_double               as is_double,
         sc.points                  as points,
         coalesce(sc.exact, false)  as exact,
         fp.submitted_at            as submitted_at,
         p.id                       as participant_id
  from competition.participants p
  join identity.users u on u.id = p.user_id
  join competition.season_fixtures sf on sf.season_id = p.season_id
  join prediction.fixture_predictions fp
    on fp.fixture_id = sf.fixture_id and fp.participant_id = p.id
  left join lateral (
    select (sum(s.points) filter (where s.grade <> 'pending'))::integer
             as points,
           bool_or(s.grade = 'exact_scoreline') as exact
    from scoring.fixture_scores s
    where s.fixture_id = fp.fixture_id
      and s.participant_id = p.id
  ) sc on true
  where sf.fixture_id in (
          select fixture_id from gamification.h2h_cup_stage_fixtures)
    and u.status <> 'suspended'
    and u.hidden_at is null
),
pick_packed as materialized (
  select string_agg(
           uuid_send(x.user_id)
             || uuid_send(x.fixture_id)
             || int2send(x.home_goals::int2)
             || int2send(x.away_goals::int2)
             || boolsend(x.is_double)
             || int4send(coalesce(x.points, '-2147483648'::int4))
             || boolsend(x.exact),
           ''::bytea
           order by x.user_id, x.fixture_id, x.submitted_at, x.participant_id
         ) as packed
  from pick_old x
),
pick_bytes as materialized (
  select substring(p.packed from n.i * 42 + 1 for 42) as b
  from pick_packed p
  cross join lateral generate_series(0, length(p.packed) / 42 - 1) as n(i)
),
pick_new as materialized (
  select encode(substring(b from 1 for 16), 'hex')::uuid  as user_id,
         encode(substring(b from 17 for 16), 'hex')::uuid as fixture_id,
         (get_byte(b, 32) << 8) | get_byte(b, 33)         as home_goals,
         (get_byte(b, 34) << 8) | get_byte(b, 35)         as away_goals,
         get_byte(b, 36) <> 0                             as is_double,
         nullif(
           case when get_byte(b, 37) >= 128 then -4294967296 else 0 end
             + (get_byte(b, 37)::bigint << 24)
             + (get_byte(b, 38) << 16)
             + (get_byte(b, 39) << 8)
             + get_byte(b, 40),
           -2147483648
         )::integer                                       as points,
         get_byte(b, 41) <> 0                             as exact
  from pick_bytes
),
pick_cmp as materialized (
  select user_id, fixture_id, home_goals, away_goals, is_double, points, exact
  from pick_old
)
select
  (select count(*) from score_old) as score_rows,
  (select count(*) from (select * from score_old
                         except all select * from score_new) a)
  + (select count(*) from (select * from score_new
                           except all select * from score_old) b)
    as score_diff,
  (select count(*) from pick_cmp) as pick_rows,
  (select count(*) from (select * from pick_cmp
                         except all select * from pick_new) c)
  + (select count(*) from (select * from pick_new
                           except all select * from pick_cmp) d)
    as picks_diff;
