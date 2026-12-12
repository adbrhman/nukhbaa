import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/gamification/postgres_friend_duel_pick_reader.dart';
import 'package:infrastructure/src/gamification/postgres_friend_duel_sheet_reader.dart';
import 'package:infrastructure/src/gamification/postgres_h2h_round_fixture_reader.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

typedef _Rows = List<Map<String, dynamic>>;

const _duelId = FriendDuelId('d0000000-0000-4000-8000-000000000001');
const _me = UserId('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
const _them = UserId('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');
const _f1 = 'f1000000-0000-4000-8000-000000000001';
const _f2 = 'f2000000-0000-4000-8000-000000000002';
final _at = DateTime.utc(2026, 12, 12, 9);

final _room = FriendDuel.fromStored(
  id: _duelId,
  groupId: const GroupId('90000000-0000-4000-8000-000000000001'),
  creatorId: _me,
  name: 'Room',
  size: 10,
  status: FriendDuelStatus.running,
  approvedBy: const UserId('f0000000-0000-4000-8000-00000000000f'),
  approvedAt: _at,
  suspendedAt: null,
  deletedAt: null,
  createdAt: _at,
);

/// Answers each query with the next scripted response (the last one again
/// once they run out), recording what was asked. The SQL itself needs a real
/// database.
final class _FakeConnection implements PostgresConnection {
  _FakeConnection(this._responses);

  final List<Result<_Rows>> _responses;
  final List<String> sqls = [];
  final List<Map<String, Object?>> parameters = [];

  @override
  Future<Result<_Rows>> query(
    String sql, {
    Map<String, Object?> parameters = const {},
  }) async {
    // The driver refuses a missing and a superfluous parameter alike.
    final named = {
      for (final m in RegExp(r'(?<!@)@([a-z_]+)').allMatches(sql)) m.group(1)!,
    };
    expect(parameters.keys.toSet(), named, reason: sql);
    final index = sqls.length;
    sqls.add(sql);
    this.parameters.add(parameters);
    return _responses[index < _responses.length
        ? index
        : _responses.length - 1];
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

_FakeConnection _answers(List<_Rows> rows) =>
    _FakeConnection([for (final r in rows) Result.ok(r)]);

Map<String, dynamic> _fixtureRow(
  String id,
  Object? kickoff, {
  bool counted = true,
  int? home,
  int? away,
}) => {
  'fixture_id': id,
  'home_team': 'Home $id',
  'away_team': 'Away $id',
  'home_team_id': null,
  'away_team_id': 'team-away',
  'kickoff_at': kickoff,
  'counted': counted,
  'home_goals': home,
  'away_goals': away,
};

Map<String, dynamic> _pickRow(
  UserId user,
  String fixture,
  int home,
  int away, {
  bool isDouble = false,
  Object? points,
  bool exact = false,
}) => {
  'user_id': user.value,
  'fixture_id': fixture,
  'home_goals': home,
  'away_goals': away,
  'is_double': isDouble,
  'points': points,
  'exact': exact,
};

Future<Result<List<H2hRoundFixture>>> _read(
  _FakeConnection connection, {
  UserId? opponent = _them,
  int round = 3,
}) => PostgresFriendDuelPickReader(connection).fixturesOf(
  duel: _room,
  round: round,
  reader: _me,
  opponent: opponent,
  nowUtc: DateTime.utc(2026, 12, 14, 13),
);

void main() {
  group('PostgresFriendDuelPickReader', () {
    test('a round with no fixture asks nothing more', () async {
      final connection = _answers([<Map<String, dynamic>>[]]);

      final result = await _read(connection);

      expect((result as Ok<List<H2hRoundFixture>>).value, isEmpty);
      expect(connection.sqls, hasLength(1));
      expect(connection.parameters.single, {
        'duel_id': _duelId.value,
        'round': 3,
      });
    });

    test('maps the fixtures and folds each player\'s participations', () async {
      final connection = _answers([
        [
          _fixtureRow(_f1, DateTime.utc(2026, 12, 14, 12), home: 2, away: 1),
          _fixtureRow(_f2, '2026-12-14T15:00:00Z', counted: false),
        ],
        [
          // Two participations of mine on f1: the first pick is kept, the
          // points add up, exact when either says so.
          _pickRow(_me, _f1, 2, 1, isDouble: true, points: 6, exact: true),
          _pickRow(_me, _f1, 0, 0, points: BigInt.from(1)),
          _pickRow(_me, _f2, 1, 1),
          _pickRow(_them, _f1, 1, 0, points: 3),
        ],
      ]);

      final result = await _read(connection);

      final fixtures = (result as Ok<List<H2hRoundFixture>>).value;
      expect(fixtures.map((f) => f.fixtureId).toList(), [_f1, _f2]);

      final f1 = fixtures[0];
      expect(f1.homeTeam, 'Home $_f1');
      expect(f1.homeTeamId, isNull);
      expect(f1.awayTeamId, 'team-away');
      expect(f1.kickoffAt, DateTime.utc(2026, 12, 14, 12));
      expect(f1.counted, isTrue);
      expect((f1.homeGoals, f1.awayGoals), (2, 1));
      expect(f1.mine!.homeGoals, 2);
      expect(f1.mine!.isDouble, isTrue);
      expect(f1.mine!.points, 7);
      expect(f1.mine!.exact, isTrue);
      expect(f1.theirs!.homeGoals, 1);
      expect(f1.theirs!.points, 3);

      final f2 = fixtures[1];
      expect(f2.counted, isFalse);
      expect(f2.kickoffAt, DateTime.utc(2026, 12, 14, 15));
      expect(f2.homeGoals, isNull);
      expect(f2.mine!.points, isNull, reason: 'no final score yet');
      expect(f2.theirs, isNull);

      expect(connection.parameters[0], {'duel_id': _duelId.value, 'round': 3});
      expect(connection.parameters[1], {
        'fixture_ids': '$_f1,$_f2',
        'reader': _me.value,
        'opponent': _them.value,
        'now': DateTime.utc(2026, 12, 14, 13),
      });
    });

    test('with no opponent none is asked for and none is returned', () async {
      final connection = _answers([
        [_fixtureRow(_f1, DateTime.utc(2026, 12, 14, 12))],
        [_pickRow(_me, _f1, 1, 0), _pickRow(_them, _f1, 3, 3)],
      ]);

      final result = await _read(connection, opponent: null);

      final fixture = (result as Ok<List<H2hRoundFixture>>).value.single;
      expect(fixture.mine!.homeGoals, 1);
      expect(fixture.theirs, isNull);
      expect(connection.parameters[1]['opponent'], isNull);
    });

    test('the opponent\'s picks are masked by the kickoff in SQL, with the '
        'head-to-head statement unchanged', () {
      const sql = PostgresFriendDuelPickReader.picksSql;

      expect(sql, PostgresH2hRoundFixtureReader.picksSql);
      expect(sql, contains('p.user_id = @reader::uuid'));
      expect(sql, contains('p.user_id = @opponent::uuid'));
      expect(sql, contains('fs.kickoff_at <= @now::timestamptz'));
    });

    test('the fixtures come from the room\'s own definition of its rounds', () {
      const sql = PostgresFriendDuelPickReader.fixturesSql;

      expect(sql, startsWith(PostgresFriendDuelSheetReader.roomRoundsCte));
      expect(sql, contains('WHERE rr.round_no = @round::integer'));
      expect(sql, contains('JOIN gamification.h2h_round_fixtures f'));
      expect(sql, contains('NOT fs.is_test'));
    });

    test('a fixture row without an id is a transient error', () async {
      final result = await _read(
        _answers([
          [_fixtureRow('', DateTime.utc(2026, 12, 14, 12))],
        ]),
      );

      final error = (result as Err<List<H2hRoundFixture>>).error;
      expect(error.code, 'friend_duel.row_corrupt');
      expect(error.kind, ErrorKind.transient);
    });

    test('a prediction row that cannot be read is a transient error', () async {
      final connection = _answers([
        [_fixtureRow(_f1, DateTime.utc(2026, 12, 14, 12))],
        [
          {..._pickRow(_me, _f1, 1, 0), 'home_goals': null},
        ],
      ]);

      final result = await _read(connection);

      final error = (result as Err<List<H2hRoundFixture>>).error;
      expect(error.code, 'friend_duel.row_corrupt');
      expect(error.kind, ErrorKind.transient);
    });

    test('a failing connection is passed on, at either query', () async {
      const failure = AppError.transient('db.down', 'down');

      final first = await _read(_FakeConnection([const Result.err(failure)]));
      expect((first as Err<List<H2hRoundFixture>>).error.code, 'db.down');

      final second = await _read(
        _FakeConnection([
          Result.ok([_fixtureRow(_f1, DateTime.utc(2026, 12, 14, 12))]),
          const Result.err(failure),
        ]),
      );
      expect((second as Err<List<H2hRoundFixture>>).error.code, 'db.down');
    });
  });
}
