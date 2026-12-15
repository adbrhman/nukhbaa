import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/group/postgres_group_duel_store.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// NKsqd08d3
typedef _Rows = List<Map<String, dynamic>>;

const String _cycleId = 'd0000000-0000-4000-8000-000000000002';
const String _dayId = 'c0000000-0000-4000-8000-000000000003';

GroupId _group() => const GroupId('90000000-0000-4000-8000-000000000001');

UserId _user(int i) =>
    UserId('a0000000-0000-4000-8000-${i.toString().padLeft(12, '0')}');

DateTime _date(int d) => DateTime.utc(2026, 12, d);

Map<String, dynamic> _stateRow({
  String id = _cycleId,
  String cycleNo = '2',
  String settledDays = '3',
  Object? lastDay = '2026-12-14',
}) => {
  'id': id,
  'cycle_no': cycleNo,
  'starts_on': '2026-12-09',
  'settled_days': settledDays,
  'last_day': lastDay,
};

List<Map<String, dynamic>> _roster() => [
  for (var i = 1; i <= 6; i++) {'user_id': _user(i).value},
];

Result<_Rows> _locked() => Result.ok([
  {'id': _group().value},
]);

GroupDuelDayWrite _day({
  GroupDuelDayStatus status = GroupDuelDayStatus.settled,
  GroupDuelNewCycle? newCycle,
  int? dayNo = 0,
  UserId? resting,
  List<GroupDuelPairWrite>? pairs,
}) => GroupDuelDayWrite(
  groupId: _group(),
  cycleId: const GroupDuelCycleId(_cycleId),
  dayId: const GroupDuelDayId(_dayId),
  day: _date(15),
  status: status,
  newCycle: newCycle,
  dayNo: dayNo,
  resting: resting,
  pairs:
      pairs ??
      [
        GroupDuelPairWrite(
          first: _user(1),
          second: _user(2),
          firstPoints: 3,
          secondPoints: 1,
          result: GroupDuelResult.firstWins,
        ),
        GroupDuelPairWrite(
          first: _user(3),
          second: _user(4),
          firstPoints: 2,
          secondPoints: 2,
          result: GroupDuelResult.draw,
        ),
        GroupDuelPairWrite(
          first: _user(6),
          second: _user(5),
          firstPoints: 0,
          secondPoints: 4,
          result: GroupDuelResult.secondWins,
        ),
      ],
);

/// Answers each statement in order; what is not answered is an empty list.
final class _FakeConnection implements PostgresConnection {
  _FakeConnection(this._answers);

  final List<Result<_Rows>> _answers;
  int _calls = 0;
  int transactions = 0;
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
  ) {
    transactions += 1;
    return action(this);
  }

  @override
  Future<void> close() async {}
}

Future<Result<GroupDuelState>> _state(_FakeConnection db) =>
    PostgresGroupDuelStore(db).stateOf(_group());

Future<Result<void>> _write(_FakeConnection db, GroupDuelDayWrite write) =>
    PostgresGroupDuelStore(db).writeDay(write);

String _code<T>(Result<T> result) => (result as Err<T>).error.code;

void main() {
  group('stateOf', () {
    test('a group that has played nothing has no cycle and no day', () async {
      final db = _FakeConnection([const Result.ok(<Map<String, dynamic>>[])]);

      final result = await _state(db);

      final state = (result as Ok<GroupDuelState>).value;
      expect(state.cycle, isNull);
      expect(state.lastDay, isNull);
      expect(db.statements, hasLength(1));
      expect(db.parameters.single['group_id'], _group().value);
    });

    test('answers the newest cycle with its roster and the last day', () async {
      final db = _FakeConnection([
        Result.ok([_stateRow()]),
        Result.ok(_roster()),
      ]);

      final result = await _state(db);

      final state = (result as Ok<GroupDuelState>).value;
      final cycle = state.cycle!;
      expect(cycle.id, const GroupDuelCycleId(_cycleId));
      expect(cycle.cycleNo, 2);
      expect(cycle.startsOn, _date(9));
      expect(cycle.settledDays, 3);
      expect(cycle.roster, [for (var i = 1; i <= 6; i++) _user(i)]);
      expect(state.lastDay, _date(14));
      expect(db.statements, hasLength(2));
      expect(db.statements.first, contains('ORDER BY c.cycle_no DESC'));
      expect(db.parameters[1]['cycle_id'], _cycleId);
    });

    test('a row of the wrong shape is corrupt', () async {
      final badId = _FakeConnection([
        Result.ok([_stateRow(id: 'nope')]),
      ]);
      final noLastDay = _FakeConnection([
        Result.ok([_stateRow(lastDay: null)]),
      ]);
      final twoRows = _FakeConnection([
        Result.ok([_stateRow(), _stateRow()]),
      ]);
      final noRoster = _FakeConnection([
        Result.ok([_stateRow()]),
        const Result.ok(<Map<String, dynamic>>[]),
      ]);
      final badMember = _FakeConnection([
        Result.ok([_stateRow()]),
        Result.ok([
          {'user_id': 'nope'},
        ]),
      ]);

      expect(_code(await _state(badId)), 'group_duel.row_corrupt');
      expect(_code(await _state(noLastDay)), 'group_duel.row_corrupt');
      expect(_code(await _state(twoRows)), 'group_duel.row_corrupt');
      expect(_code(await _state(noRoster)), 'group_duel.row_corrupt');
      expect(_code(await _state(badMember)), 'group_duel.row_corrupt');
    });

    test('a database failure reaches the caller as it is', () async {
      final first = _FakeConnection([
        const Result.err(AppError.transient('db.query_failed', 'down')),
      ]);
      final second = _FakeConnection([
        Result.ok([_stateRow()]),
        const Result.err(AppError.transient('db.query_timeout', 'slow')),
      ]);

      final firstFailure = await _state(first);
      final secondFailure = await _state(second);

      expect(
        (firstFailure as Err<GroupDuelState>).error.kind,
        ErrorKind.transient,
      );
      expect(_code(firstFailure), 'db.query_failed');
      expect(_code(secondFailure), 'db.query_timeout');
    });
  });

  group('writeDay', () {
    test('writes a settled day and its pairs in one transaction', () async {
      final db = _FakeConnection([_locked()]);

      final result = await _write(db, _day());

      expect(result, isA<Ok<void>>());
      expect(db.transactions, 1);
      expect(db.statements, hasLength(3));
      expect(db.statements[0], contains('FOR UPDATE'));
      expect(db.statements[1], contains('group_duel_days'));
      expect(db.statements[2], contains('group_duel_pairs'));
      expect(db.parameters[0]['group_id'], _group().value);
      expect(db.parameters[1]['id'], _dayId);
      expect(db.parameters[1]['group_id'], _group().value);
      expect(db.parameters[1]['cycle_id'], _cycleId);
      expect(db.parameters[1]['day'], '2026-12-15');
      expect(db.parameters[1]['status'], 'settled');
      expect(db.parameters[1]['day_no'], 0);
      expect(db.parameters[1]['resting'], isNull);
    });

    test('every pair goes in one statement, in the order given', () async {
      final db = _FakeConnection([_locked()]);

      await _write(db, _day());

      final pairs = db.parameters[2];
      expect(pairs['day_id'], _dayId);
      expect(pairs['cycle_id'], _cycleId);
      expect(
        pairs['first_ids'],
        '${_user(1).value},${_user(3).value},${_user(6).value}',
      );
      expect(
        pairs['second_ids'],
        '${_user(2).value},${_user(4).value},${_user(5).value}',
      );
      expect(pairs['first_points'], '3,2,0');
      expect(pairs['second_points'], '1,2,4');
      expect(pairs['results'], 'first_wins,draw,second_wins');
    });

    test(
      'the first day of a cycle writes the cycle and its roster first',
      () async {
        final db = _FakeConnection([_locked()]);
        final newCycle = GroupDuelNewCycle(
          id: const GroupDuelCycleId(_cycleId),
          cycleNo: 2,
          startsOn: _date(15),
          roster: [for (var i = 1; i <= 6; i++) _user(i)],
        );

        final result = await _write(db, _day(newCycle: newCycle));

        expect(result, isA<Ok<void>>());
        expect(db.statements, hasLength(5));
        expect(db.statements[1], contains('group_duel_cycles'));
        expect(db.statements[2], contains('group_duel_members'));
        expect(db.statements[3], contains('group_duel_days'));
        expect(db.statements[4], contains('group_duel_pairs'));
        expect(db.parameters[1]['id'], _cycleId);
        expect(db.parameters[1]['group_id'], _group().value);
        expect(db.parameters[1]['cycle_no'], 2);
        expect(db.parameters[1]['starts_on'], '2026-12-15');
        expect(db.parameters[2]['cycle_id'], _cycleId);
        expect(
          db.parameters[2]['user_ids'],
          [for (var i = 1; i <= 6; i++) _user(i).value].join(','),
        );
      },
    );

    test('a cancelled day has no number and no pairs', () async {
      final db = _FakeConnection([_locked()]);

      final result = await _write(
        db,
        _day(
          status: GroupDuelDayStatus.cancelled,
          dayNo: null,
          pairs: const <GroupDuelPairWrite>[],
        ),
      );

      expect(result, isA<Ok<void>>());
      expect(db.statements, hasLength(2));
      expect(db.parameters[1]['status'], 'cancelled');
      expect(db.parameters[1]['day_no'], isNull);
    });

    test('the member who rests is written with the day', () async {
      final db = _FakeConnection([_locked()]);

      await _write(db, _day(resting: _user(7)));

      expect(db.parameters[1]['resting'], _user(7).value);
    });

    test('a group that is gone is refused after the lock', () async {
      final db = _FakeConnection([const Result.ok(<Map<String, dynamic>>[])]);

      final result = await _write(db, _day());

      expect(_code(result), 'group_duel.write_refused');
      expect(db.statements, hasLength(1));
    });

    test('a failing statement stops the rest and reaches the caller', () async {
      final db = _FakeConnection([
        _locked(),
        const Result.err(AppError.transient('db.query_failed', 'down')),
      ]);

      final result = await _write(db, _day());

      expect((result as Err<void>).error.kind, ErrorKind.transient);
      expect(_code(result), 'db.query_failed');
      expect(db.statements, hasLength(2));
    });

    test('a failure of the lock reaches the caller as it is', () async {
      final db = _FakeConnection([
        const Result.err(AppError.transient('db.query_timeout', 'slow')),
      ]);

      final result = await _write(db, _day());

      expect(_code(result), 'db.query_timeout');
      expect(db.statements, hasLength(1));
    });
  });

  group('refusalOf', () {
    test('a day that is written or out of order is day_exists', () {
      for (final constraint in const <String>[
        'group_duel_days_group_day_uniq',
        'group_duel_days_in_order',
        'group_duel_days_in_sequence',
        'group_duel_days_cycle_full',
        'group_duel_cycles_group_no_uniq',
        'group_duel_cycles_in_order',
      ]) {
        expect(
          PostgresGroupDuelStore.refusalOf(
            code: constraint.endsWith('uniq') ? '23505' : '23514',
            constraint: constraint,
          )?.code,
          'group_duel.day_exists',
          reason: constraint,
        );
      }
    });

    test('any other guard of the database is write_refused', () {
      expect(
        PostgresGroupDuelStore.refusalOf(
          code: '23514',
          constraint: 'group_duel_days_min_members',
        )?.code,
        'group_duel.write_refused',
      );
      expect(
        PostgresGroupDuelStore.refusalOf(
          code: '23503',
          constraint: 'group_duel_pairs_day_fkey',
        )?.code,
        'group_duel.write_refused',
      );
      expect(
        PostgresGroupDuelStore.refusalOf(code: '23514')?.code,
        'group_duel.write_refused',
      );
    });

    test('an outage is not a refusal', () {
      expect(PostgresGroupDuelStore.refusalOf(code: '40001'), isNull);
      expect(PostgresGroupDuelStore.refusalOf(code: '08006'), isNull);
      expect(PostgresGroupDuelStore.refusalOf(), isNull);
    });

    test('a refusal is an invariant, not a transient fault', () {
      expect(
        PostgresGroupDuelStore.refusalOf(
          code: '23505',
          constraint: 'group_duel_days_group_day_uniq',
        )?.kind,
        ErrorKind.invariant,
      );
    });
  });
}
