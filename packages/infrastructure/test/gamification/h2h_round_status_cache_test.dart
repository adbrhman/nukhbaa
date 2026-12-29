import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/gamification/cached_h2h_sheet_reader.dart';
import 'package:infrastructure/src/gamification/h2h_round_status_cache.dart';
import 'package:infrastructure/src/gamification/postgres_h2h_sheet_reader.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

const _league1 = H2hLeagueId('11111111-0000-4000-8000-000000000001');
const _league2 = H2hLeagueId('11111111-0000-4000-8000-000000000002');
const _league3 = H2hLeagueId('11111111-0000-4000-8000-000000000003');

H2hRound _round({DateTime? lockedAt}) => H2hRound(
  id: const H2hRoundId('22222222-0000-4000-8000-000000000001'),
  monthStart: DateTime.utc(2026, 12),
  number: 1,
  day: DateTime.utc(2026, 12, 3),
  fixtureCount: 3,
  approvedBy: null,
  lockedAt: lockedAt,
);

final class _Connection implements PostgresConnection {
  final List<String> sqls = [];
  bool statusFails = false;

  int get statusReads =>
      sqls.where((sql) => sql == PostgresH2hSheetReader.roundStatusSql).length;

  @override
  Future<Result<List<Map<String, dynamic>>>> query(
    String sql, {
    Map<String, Object?> parameters = const {},
  }) async {
    sqls.add(sql);
    if (sql != PostgresH2hSheetReader.roundStatusSql) {
      return const Result.ok(<Map<String, dynamic>>[]);
    }
    if (statusFails) {
      return const Result.err(AppError.transient('db.down', 'down'));
    }
    return const Result.ok([
      {'round_no': 1, 'fixtures': 3, 'settled': 3, 'last_kickoff': null},
    ]);
  }

  @override
  Future<Result<bool>> ping() async => const Result.ok(true);

  @override
  Future<Result<T>> runInTransaction<T>(
    Future<Result<T>> Function(DbExecutor tx) action,
  ) async => action(this);

  @override
  Future<void> close() async {}
}

void main() {
  late DateTime clock;
  late _Connection connection;
  late CachedH2hSheetReader sheets;

  setUp(() {
    clock = DateTime.utc(2026, 12, 29, 20);
    connection = _Connection();
    final status = H2hRoundStatusCache(now: () => clock);
    final source = PostgresH2hSheetReader(connection, roundStatus: status);
    sheets = CachedH2hSheetReader(
      sheets: source,
      outcomes: source,
      roundStatus: status,
      now: () => clock,
    );
  });

  Future<Result<H2hGroupSheet>> read(H2hLeagueId league, [H2hRound? round]) =>
      sheets.sheetOf(leagueId: league, rounds: [round ?? _round()]);

  test('groups of one month share one status read', () async {
    final both = await Future.wait([read(_league1), read(_league2)]);
    await read(_league3);

    expect(connection.statusReads, 1);
    for (final result in both) {
      expect((result as Ok<H2hGroupSheet>).value.settledRounds, {1});
    }
  });

  test('forget reads the status again', () async {
    await read(_league1);
    sheets.forget();
    await read(_league1);

    expect(connection.statusReads, 2);
  });

  test('a held status expires after ten seconds', () async {
    await read(_league1);
    clock = clock.add(const Duration(seconds: 10));
    await read(_league2);

    expect(connection.statusReads, 2);
  });

  test('a newly locked round is read at once', () async {
    await read(_league1);
    await read(_league2, _round(lockedAt: clock));

    expect(connection.statusReads, 2);
  });

  test('a failed read is not held', () async {
    connection.statusFails = true;
    expect(await read(_league1), isA<Err<H2hGroupSheet>>());
    connection.statusFails = false;
    expect(await read(_league1), isA<Ok<H2hGroupSheet>>());

    expect(connection.statusReads, 2);
  });
}
