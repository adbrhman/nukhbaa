import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/group/postgres_group_duel_day_reader.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// NKsqd08d2a
typedef _Rows = List<Map<String, dynamic>>;

GroupId _group() => const GroupId('90000000-0000-4000-8000-000000000001');

UserId _user(int i) =>
    UserId('a0000000-0000-4000-8000-${i.toString().padLeft(12, '0')}');

DateTime _date(int d) => DateTime.utc(2026, 12, d);

Map<String, dynamic> _dayRow({
  required String status,
  String? dayNo,
  String? resting,
  String cycleNo = '1',
  String rosterSize = '6',
}) => {
  'id': 'c0000000-0000-4000-8000-000000000001',
  'group_id': _group().value,
  'status': status,
  'day_no': dayNo,
  'resting_user_id': resting,
  'cycle_no': cycleNo,
  'roster_size': rosterSize,
};

Map<String, dynamic> _pairRow(int first, int second, String result) => {
  'first_user_id': _user(first).value,
  'second_user_id': _user(second).value,
  'first_points': '3',
  'second_points': '1',
  'result': result,
};

/// Answers each statement in order; a day needs one or two of them.
final class _FakeConnection implements PostgresConnection {
  _FakeConnection(this._answers);

  final List<Result<_Rows>> _answers;
  int _calls = 0;
  final List<String> statements = [];
  final List<Map<String, Object?>> parameters = [];

  @override
  Future<Result<_Rows>> query(
    String sql, {
    Map<String, Object?> parameters = const {},
  }) async {
    final named = {
      for (final m in RegExp(r'(?<!@)@([a-z_]+)').allMatches(sql)) m.group(1)!,
    };
    expect(parameters.keys.toSet(), named, reason: sql);
    statements.add(sql);
    this.parameters.add(parameters);
    final i = _calls;
    _calls += 1;
    return i < _answers.length
        ? _answers[i]
        : const Result.ok(<Map<String, dynamic>>[]);
  }

  @override
  Future<Result<bool>> ping() async => const Result.ok(true);

  @override
  Future<Result<T>> runInTransaction<T>(
    Future<Result<T>> Function(DbExecutor tx) action,
  ) => action(this);

  @override
  Future<void> close() async {}
}

Future<Result<GroupDuelDayRead?>> _read(_FakeConnection db) =>
    PostgresGroupDuelDayReader(db).dayOf(groupId: _group(), day: _date(9));

String _code<T>(Result<T> result) => (result as Err<T>).error.code;

void main() {
  test('answers the written day with its cycle numbers and pairs', () async {
    final db = _FakeConnection([
      Result.ok([_dayRow(status: 'settled', dayNo: '0')]),
      Result.ok([_pairRow(1, 2, 'first_wins'), _pairRow(3, 4, 'draw')]),
    ]);

    final result = await _read(db);

    final day = (result as Ok<GroupDuelDayRead?>).value!;
    expect(day.groupId, _group());
    expect(day.cycleNo, 1);
    expect(day.rosterSize, 6);
    expect(day.day, _date(9));
    expect(day.status, GroupDuelDayStatus.settled);
    expect(day.dayNo, 0);
    expect(day.pairs, hasLength(2));
    expect(day.pairs[0].first, _user(1));
    expect(day.pairs[0].second, _user(2));
    expect(day.pairs[0].firstPoints, 3);
    expect(day.pairs[0].secondPoints, 1);
    expect(day.pairs[0].result, GroupDuelResult.firstWins);
    expect(day.pairs[1].result, GroupDuelResult.draw);
  });

  test('a cancelled day has no number and no pairs asked for', () async {
    final db = _FakeConnection([
      Result.ok([_dayRow(status: 'cancelled')]),
    ]);

    final result = await _read(db);

    final day = (result as Ok<GroupDuelDayRead?>).value!;
    expect(day.status, GroupDuelDayStatus.cancelled);
    expect(day.dayNo, isNull);
    expect(day.resting, isNull);
    expect(day.pairs, isEmpty);
    expect(db.statements, hasLength(1));
  });

  test('a resting member is read when present', () async {
    final db = _FakeConnection([
      Result.ok([
        _dayRow(status: 'settled', dayNo: '2', resting: _user(7).value),
      ]),
      const Result.ok(<Map<String, dynamic>>[]),
    ]);

    final result = await _read(db);

    final day = (result as Ok<GroupDuelDayRead?>).value!;
    expect(day.resting, _user(7));
  });

  test('a day that is not written is Ok(null), not an error', () async {
    final db = _FakeConnection([const Result.ok(<Map<String, dynamic>>[])]);

    final result = await _read(db);

    expect((result as Ok<GroupDuelDayRead?>).value, isNull);
  });

  test(
    'asks by the group id and the Riyadh day with no extra parameter',
    () async {
      final db = _FakeConnection([const Result.ok(<Map<String, dynamic>>[])]);

      await _read(db);

      final sql = db.statements.single;
      expect(sql, contains('d.group_id = @group_id::uuid'));
      expect(sql, contains('d.day = @day::date'));
      expect(db.parameters.single['group_id'], _group().value);
      expect(db.parameters.single['day'], '2026-12-09');
    },
  );

  test('a settled day missing its number is corrupt', () async {
    final db = _FakeConnection([
      Result.ok([_dayRow(status: 'settled')]),
    ]);

    expect(_code(await _read(db)), 'group_duel.row_corrupt');
  });

  test('a row of another group is corrupt', () async {
    final db = _FakeConnection([
      Result.ok([_dayRow(status: 'cancelled')..['group_id'] = 'another-group']),
    ]);

    expect(_code(await _read(db)), 'group_duel.row_corrupt');
  });

  test('a pair row of the wrong shape is corrupt', () async {
    final db = _FakeConnection([
      Result.ok([_dayRow(status: 'settled', dayNo: '0')]),
      Result.ok([_pairRow(1, 2, 'first_wins')..['result'] = 'nope']),
    ]);

    expect(_code(await _read(db)), 'group_duel.row_corrupt');
  });

  test('a database failure reaches the caller as it is', () async {
    final db = _FakeConnection([
      const Result.err(AppError.transient('db.query_failed', 'down')),
    ]);

    final result = await _read(db);

    expect((result as Err<GroupDuelDayRead?>).error.kind, ErrorKind.transient);
    expect(_code(result), 'db.query_failed');
  });
}
