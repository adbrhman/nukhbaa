import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/group/postgres_group_duel_cycle_reader.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// NKsqd08d2b
typedef _Rows = List<Map<String, dynamic>>;

const String _cycleId = 'd0000000-0000-4000-8000-000000000002';

GroupId _group() => const GroupId('90000000-0000-4000-8000-000000000001');

UserId _user(int i) =>
    UserId('a0000000-0000-4000-8000-${i.toString().padLeft(12, '0')}');

Map<String, dynamic> _cycleRow({
  String cycleNo = '2',
  String settledDays = '3',
  Object? startsOn = '2026-12-09',
}) => {
  'id': _cycleId,
  'group_id': _group().value,
  'cycle_no': cycleNo,
  'starts_on': startsOn,
  'settled_days': settledDays,
};

Map<String, dynamic> _memberRow(int i) => {'user_id': _user(i).value};

Map<String, dynamic> _meetingRow(int first, int second, String result) => {
  'first_user_id': _user(first).value,
  'second_user_id': _user(second).value,
  'first_points': '3',
  'second_points': '1',
  'result': result,
};

List<Map<String, dynamic>> _roster() => [
  for (var i = 1; i <= 6; i++) _memberRow(i),
];

/// Answers each statement in order; a cycle needs up to three of them.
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

Future<Result<GroupDuelCycleRead?>> _read(_FakeConnection db, {int? cycleNo}) =>
    PostgresGroupDuelCycleReader(
      db,
    ).cycleOf(groupId: _group(), cycleNo: cycleNo);

String _code<T>(Result<T> result) => (result as Err<T>).error.code;

void main() {
  test('answers the newest cycle with its roster and its duels', () async {
    final db = _FakeConnection([
      Result.ok([_cycleRow()]),
      Result.ok(_roster()),
      Result.ok([
        _meetingRow(1, 2, 'first_wins'),
        _meetingRow(3, 4, 'draw'),
        _meetingRow(6, 5, 'second_wins'),
      ]),
    ]);

    final result = await _read(db);

    final cycle = (result as Ok<GroupDuelCycleRead?>).value!;
    expect(cycle.groupId, _group());
    expect(cycle.cycleNo, 2);
    expect(cycle.startsOn, DateTime.utc(2026, 12, 9));
    expect(cycle.settledDays, 3);
    expect(cycle.roster, [for (var i = 1; i <= 6; i++) _user(i)]);
    expect(cycle.meetings, hasLength(3));
    expect(cycle.meetings[0].first, _user(1));
    expect(cycle.meetings[0].second, _user(2));
    expect(cycle.meetings[0].firstPoints, 3);
    expect(cycle.meetings[0].secondPoints, 1);
    expect(cycle.meetings[0].result, GroupDuelResult.firstWins);
    expect(cycle.meetings[1].result, GroupDuelResult.draw);
    expect(cycle.meetings[2].result, GroupDuelResult.secondWins);
  });

  test('asks the newest cycle when no number is given', () async {
    final db = _FakeConnection([const Result.ok(<Map<String, dynamic>>[])]);

    await _read(db);

    expect(db.statements, hasLength(1));
    expect(db.statements.single, contains('ORDER BY c.cycle_no DESC'));
    expect(db.statements.single, contains('LIMIT 1'));
    expect(db.parameters.single['group_id'], _group().value);
    expect(db.parameters.single['cycle_no'], isNull);
  });

  test('asks a named cycle by its number', () async {
    final db = _FakeConnection([const Result.ok(<Map<String, dynamic>>[])]);

    await _read(db, cycleNo: 2);

    expect(db.parameters.single['cycle_no'], 2);
  });

  test('a cycle that is not written is Ok(null) after one statement', () async {
    final db = _FakeConnection([const Result.ok(<Map<String, dynamic>>[])]);

    final result = await _read(db, cycleNo: 9);

    expect((result as Ok<GroupDuelCycleRead?>).value, isNull);
    expect(db.statements, hasLength(1));
  });

  test('the roster and the duels are asked by the cycle id', () async {
    final db = _FakeConnection([
      Result.ok([_cycleRow()]),
      Result.ok(_roster()),
      const Result.ok(<Map<String, dynamic>>[]),
    ]);

    await _read(db);

    expect(db.statements, hasLength(3));
    expect(db.statements[1], contains('group_duel_members'));
    expect(db.statements[2], contains('group_duel_pairs'));
    expect(db.parameters[1]['cycle_id'], _cycleId);
    expect(db.parameters[2]['cycle_id'], _cycleId);
  });

  test('a cycle with no duel yet has an empty list', () async {
    final db = _FakeConnection([
      Result.ok([_cycleRow(settledDays: '0')]),
      Result.ok(_roster()),
      const Result.ok(<Map<String, dynamic>>[]),
    ]);

    final result = await _read(db);

    final cycle = (result as Ok<GroupDuelCycleRead?>).value!;
    expect(cycle.settledDays, 0);
    expect(cycle.meetings, isEmpty);
    expect(cycle.roster, hasLength(6));
  });

  test('a cycle row of another group is corrupt', () async {
    final db = _FakeConnection([
      Result.ok([_cycleRow()..['group_id'] = 'another-group']),
    ]);

    expect(_code(await _read(db)), 'group_duel.row_corrupt');
    expect(db.statements, hasLength(1));
  });

  test(
    'a cycle row missing its number or with a bad date is corrupt',
    () async {
      final noNumber = _FakeConnection([
        Result.ok([_cycleRow()..['cycle_no'] = null]),
      ]);
      final badDate = _FakeConnection([
        Result.ok([_cycleRow(startsOn: '2026-13-40')]),
      ]);

      expect(_code(await _read(noNumber)), 'group_duel.row_corrupt');
      expect(_code(await _read(badDate)), 'group_duel.row_corrupt');
    },
  );

  test('two cycle rows are corrupt', () async {
    final db = _FakeConnection([
      Result.ok([_cycleRow(), _cycleRow()]),
    ]);

    expect(_code(await _read(db)), 'group_duel.row_corrupt');
  });

  test('an empty roster or an unknown member is corrupt', () async {
    final empty = _FakeConnection([
      Result.ok([_cycleRow()]),
      const Result.ok(<Map<String, dynamic>>[]),
    ]);
    final unknown = _FakeConnection([
      Result.ok([_cycleRow()]),
      Result.ok([_memberRow(1)..['user_id'] = 'nope']),
    ]);

    expect(_code(await _read(empty)), 'group_duel.row_corrupt');
    expect(_code(await _read(unknown)), 'group_duel.row_corrupt');
  });

  test('a duel row of the wrong shape is corrupt', () async {
    final db = _FakeConnection([
      Result.ok([_cycleRow()]),
      Result.ok(_roster()),
      Result.ok([_meetingRow(1, 2, 'first_wins')..['result'] = 'nope']),
    ]);

    expect(_code(await _read(db)), 'group_duel.row_corrupt');
  });

  test('a database failure reaches the caller as it is', () async {
    final first = _FakeConnection([
      const Result.err(AppError.transient('db.query_failed', 'down')),
    ]);
    final last = _FakeConnection([
      Result.ok([_cycleRow()]),
      Result.ok(_roster()),
      const Result.err(AppError.transient('db.query_timeout', 'slow')),
    ]);

    final firstFailure = await _read(first);
    final lastFailure = await _read(last);

    expect(
      (firstFailure as Err<GroupDuelCycleRead?>).error.kind,
      ErrorKind.transient,
    );
    expect(_code(firstFailure), 'db.query_failed');
    expect(_code(lastFailure), 'db.query_timeout');
  });
}
