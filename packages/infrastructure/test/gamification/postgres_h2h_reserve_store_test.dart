import 'package:application/application.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/gamification/postgres_h2h_league_store.dart';
import 'package:infrastructure/src/gamification/postgres_h2h_newcomer_store.dart';
import 'package:infrastructure/src/gamification/postgres_h2h_reserve_store.dart';
import 'package:infrastructure/src/gamification/postgres_h2h_sheet_reader.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

const _league = '11111111-1111-4111-8111-000000000001';
const _landing = '11111111-1111-4111-8111-000000000017';
const _move = '33333333-3333-4333-8333-000000000001';
const _log = '44444444-4444-4444-8444-000000000001';
const _out = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const _in = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

final _january = DateTime.utc(2027);

final class _FakeConnection implements PostgresConnection {
  _FakeConnection(this._rows);

  final List<Map<String, dynamic>> _rows;
  final List<String> sqls = [];
  final List<Map<String, Object?>> parameters = [];
  int transactions = 0;

  @override
  Future<Result<List<Map<String, dynamic>>>> query(
    String sql, {
    Map<String, Object?> parameters = const {},
  }) async {
    sqls.add(sql);
    this.parameters.add(parameters);
    return Result.ok(_rows);
  }

  @override
  Future<Result<bool>> ping() async => const Result.ok(true);

  @override
  Future<Result<T>> runInTransaction<T>(
    Future<Result<T>> Function(DbExecutor tx) action,
  ) async {
    transactions++;
    return action(this);
  }

  @override
  Future<void> close() async {}
}

Map<String, dynamic> _row({String? landing, int? landingSlot}) => {
  'id': _move,
  'month': '2027-01-01',
  'from_round': 1,
  'out_user': _out,
  'in_user': _in,
  'league_id': _league,
  'slot': 3,
  'landing_league_id': landing,
  'landing_slot': landingSlot,
  'absent_rounds': '[{"month":"2027-01-01","round":1}]',
  'created_at': DateTime.utc(2027, 1, 2),
};

T _ok<T>(Result<T> result) => (result as Ok<T>).value;

void main() {
  test('reserves are read in the order the owner added them', () async {
    final connection = _FakeConnection([
      {'user_id': _in},
      {'user_id': _out},
    ]);
    final users = _ok(
      await PostgresH2hReserveStore(connection).reservesOf(_january),
    );
    expect([for (final u in users) u.value], [_in, _out]);
    expect(connection.parameters.single, {'month': '2027-01-01'});
    expect(
      PostgresH2hReserveStore.reservesSql,
      contains('ORDER BY created_at'),
    );
  });

  test('a move is read with and without a landing seat', () async {
    final landed = _ok(
      await PostgresH2hReserveStore(
        _FakeConnection([_row(landing: _landing, landingSlot: 4)]),
      ).movesOf(_january),
    ).single;
    expect(landed.landing?.leagueId.value, _landing);
    expect(landed.landing?.slot, 4);
    expect(landed.absentRounds.single.round, 1);

    final seatless = _ok(
      await PostgresH2hReserveStore(
        _FakeConnection([_row()]),
      ).movesOf(_january),
    ).single;
    expect(seatless.landing, isNull);
  });

  test('a landing group without a slot is a corrupt row', () async {
    final result = await PostgresH2hReserveStore(
      _FakeConnection([_row(landing: _landing)]),
    ).movesOf(_january);
    expect(result, isA<Err<List<H2hReserveMove>>>());
  });

  test('a move and its log go in one transaction', () async {
    final read = _ok(
      await PostgresH2hReserveStore(
        _FakeConnection([_row()]),
      ).movesOf(_january),
    ).single;
    final connection = _FakeConnection(const []);
    _ok(
      await PostgresH2hReserveStore(
        connection,
      ).recordMove(move: read, logId: _log),
    );
    expect(connection.transactions, 1);
    expect(connection.sqls, [
      PostgresH2hReserveStore.insertMoveSql,
      PostgresH2hReserveStore.logSql,
    ]);
    expect(connection.parameters.first['landing_league_id'], isNull);
    expect(connection.parameters.first['landing_slot'], isNull);
    expect(connection.parameters.last['actor'], isNull);
  });

  test('every reader of seat holders reads the reserve moves', () {
    const table = 'FROM gamification.h2h_reserve_moves rm';
    for (final sql in [
      PostgresH2hLeagueStore.seatSql,
      PostgresH2hSheetReader.membersSql,
      PostgresH2hSheetReader.scoresSql,
      PostgresH2hNewcomerStore.openSeatSql,
    ]) {
      expect(sql, contains(table));
    }
    expect(
      PostgresH2hNewcomerStore.openSeatSql,
      contains('rm.landing_league_id IS NOT NULL'),
    );
  });
}
