import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:shared/shared.dart';

/// [LiveScoreCorrectionJournal] over `football_data.live_score_corrections`
/// (migration 0232, hard03a): one row appended per admin action on a running
/// score, a `set` with its four figures or a `clear` with none. Nothing is
/// updated or deleted (the table refuses both).
///
/// The standing correction of a fixture is its latest row when that row is a
/// `set`, which is what [standing] reads. Writes run one after another in the
/// order they were asked, so a `set` followed at once by a `clear` lands in
/// that order and the latest row is the one the admin made last.
///
/// Total: never throws; a driver failure is a transient error from the
/// connection, a malformed row a transient
/// `football_data.correction_row_corrupt`.
final class PostgresLiveScoreCorrectionJournal
    implements LiveScoreCorrectionJournal {
  /// Creates the journal over an open [PostgresConnection].
  PostgresLiveScoreCorrectionJournal(this._connection);

  final PostgresConnection _connection;

  /// The write asked last; the next one starts when it ends.
  Future<void> _tail = Future<void>.value();

  static const String _setSql = '''
INSERT INTO football_data.live_score_corrections
  (fixture_id, action, home_goals, away_goals, base_home_goals,
   base_away_goals, corrected_by, corrected_at)
VALUES (@fixture::uuid, 'set', @home::integer, @away::integer,
        @base_home::integer, @base_away::integer, @actor::uuid,
        @at::timestamptz)
''';

  static const String _clearSql = '''
INSERT INTO football_data.live_score_corrections
  (fixture_id, action, corrected_by, corrected_at)
VALUES (@fixture::uuid, 'clear', @actor::uuid, @at::timestamptz)
''';

  static const String _standingSql = '''
SELECT latest.fixture_id::text AS fixture_id,
       latest.home_goals,
       latest.away_goals,
       latest.base_home_goals,
       latest.base_away_goals,
       latest.corrected_at
FROM (
  SELECT DISTINCT ON (fixture_id)
         fixture_id, action, home_goals, away_goals, base_home_goals,
         base_away_goals, corrected_at
  FROM football_data.live_score_corrections
  WHERE corrected_at >= @since::timestamptz
  ORDER BY fixture_id, id DESC
) latest
WHERE latest.action = 'set'
''';

  @override
  Future<Result<void>> recordSet({
    required String fixtureId,
    required UserId actor,
    required LiveScoreCorrection correction,
  }) => _inOrder(
    () => _write(_setSql, {
      'fixture': fixtureId,
      'home': correction.homeGoals,
      'away': correction.awayGoals,
      'base_home': correction.baseHomeGoals,
      'base_away': correction.baseAwayGoals,
      'actor': actor.value,
      'at': correction.setAt.toUtc().toIso8601String(),
    }),
  );

  @override
  Future<Result<void>> recordClear({
    required String fixtureId,
    required UserId actor,
    required DateTime at,
  }) => _inOrder(
    () => _write(_clearSql, {
      'fixture': fixtureId,
      'actor': actor.value,
      'at': at.toUtc().toIso8601String(),
    }),
  );

  @override
  Future<Result<Map<String, LiveScoreCorrection>>> standing({
    required DateTime since,
  }) async {
    final result = await _connection.query(
      _standingSql,
      parameters: {'since': since.toUtc().toIso8601String()},
    );
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final out = <String, LiveScoreCorrection>{};
    for (final Map<String, dynamic> row
        in (result as Ok<List<Map<String, dynamic>>>).value) {
      final Object? fixture = row['fixture_id'];
      final Object? home = row['home_goals'];
      final Object? away = row['away_goals'];
      final Object? baseHome = row['base_home_goals'];
      final Object? baseAway = row['base_away_goals'];
      final DateTime? at = switch (row['corrected_at']) {
        final DateTime t => t.toUtc(),
        final String s => DateTime.tryParse(s)?.toUtc(),
        _ => null,
      };
      if (fixture is! String ||
          home is! int ||
          away is! int ||
          baseHome is! int ||
          baseAway is! int ||
          at == null) {
        return const Result.err(_corrupt);
      }
      out[fixture] = LiveScoreCorrection(
        homeGoals: home,
        awayGoals: away,
        baseHomeGoals: baseHome,
        baseAwayGoals: baseAway,
        setAt: at,
      );
    }
    return Result.ok(out);
  }

  Future<Result<void>> _write(
    String sql,
    Map<String, Object?> parameters,
  ) async {
    final result = await _connection.query(sql, parameters: parameters);
    return switch (result) {
      Err<List<Map<String, dynamic>>>(:final error) => Result.err(error),
      Ok<List<Map<String, dynamic>>>() => const Result.ok(null),
    };
  }

  /// Runs [job] when every write asked before it has ended, whatever became
  /// of them.
  Future<Result<void>> _inOrder(Future<Result<void>> Function() job) {
    final run = _tail.then((_) => job());
    _tail = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  static const AppError _corrupt = AppError.transient(
    'football_data.correction_row_corrupt',
    'A live score correction row is invalid',
  );
}
