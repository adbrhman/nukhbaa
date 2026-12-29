import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/gamification/postgres_friend_duel_sheet_reader.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

typedef _Rows = List<Map<String, dynamic>>;

const _duelId = FriendDuelId('d0000000-0000-4000-8000-000000000001');
const _first = UserId('a0000000-0000-4000-8000-000000000001');
const _second = UserId('a0000000-0000-4000-8000-000000000002');
final _at = DateTime.utc(2026, 12, 12, 9);

final _room = FriendDuel.fromStored(
  id: _duelId,
  groupId: const GroupId('90000000-0000-4000-8000-000000000001'),
  creatorId: _first,
  name: 'Room',
  size: 10,
  status: FriendDuelStatus.running,
  approvedBy: const UserId('f0000000-0000-4000-8000-00000000000f'),
  approvedAt: _at,
  suspendedAt: null,
  deletedAt: null,
  createdAt: _at,
);

Map<String, dynamic> _round(
  int number, {
  required bool locked,
  required int settled,
  int fixtures = 6,
}) => {
  'round_no': number,
  'day': '2026-12-1${number + 2}',
  'locked': locked,
  'first_kickoff': DateTime.utc(2026, 12, number + 12, 15),
  'fixtures': fixtures,
  'settled': settled,
};

Map<String, dynamic> _finalist(UserId user, {int? rank, int finalRounds = 1}) =>
    {
      'user_id': user.value,
      'final_points': 9,
      'final_predicted': 6,
      'room_correct': 21,
      'monthly_rank': rank,
      'final_rounds': finalRounds,
    };

/// Answers each query with the next scripted rows (none once they run out),
/// recording what was asked. The SQL itself needs a real database.
final class _FakeConnection implements PostgresConnection {
  _FakeConnection([this._responses = const [], this._failure]);

  final List<_Rows> _responses;
  final AppError? _failure;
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
    final failure = _failure;
    if (failure != null) {
      return Result.err(failure);
    }
    return Result.ok(index < _responses.length ? _responses[index] : []);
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

void main() {
  test('sheetOf reads the seats, the turns, the rounds and the scores; only '
      'a locked round is locked, settled or has a first kickoff', () async {
    final db = _FakeConnection([
      [
        {'user_id': _first.value, 'slot': 0, 'joined_at': _at},
        {'user_id': _second.value, 'slot': 1, 'joined_at': _at},
      ],
      [
        {'turns': '2,1,3'},
      ],
      [
        _round(1, locked: true, settled: 6),
        _round(2, locked: true, settled: 4),
        _round(3, locked: false, settled: 0),
      ],
      [
        {
          'user_id': _first.value,
          'round_no': 1,
          'points': 12,
          'exact_count': 2,
          'predicted_count': 6,
        },
      ],
    ]);

    final result = await PostgresFriendDuelSheetReader(db).sheetOf(_room);

    final sheet = (result as Ok<FriendDuelSheet>).value;
    expect(sheet.members.map((m) => m.slot), [0, 1]);
    expect(sheet.turns, [2, 1, 3]);
    expect(sheet.rounds.map((r) => r.number), [1, 2, 3]);
    expect(sheet.rounds.first.day, DateTime.utc(2026, 12, 13));
    expect(sheet.lockedRounds, {1, 2});
    expect(sheet.settledRounds, {1});
    expect(sheet.firstKickoffs.keys, [1, 2]);
    expect(sheet.fixtureCounts, {1: 6, 2: 6, 3: 6});
    expect(sheet.scores.single.points, 12);
    expect(db.sqls, hasLength(4));
  });

  test('a locked round whose fixtures were all cancelled keeps its number and '
      'is settled', () async {
    final db = _FakeConnection([
      [],
      [],
      [
        _round(1, locked: true, settled: 0, fixtures: 0),
        _round(2, locked: false, settled: 0),
      ],
      [],
    ]);

    final result = await PostgresFriendDuelSheetReader(db).sheetOf(_room);

    final sheet = (result as Ok<FriendDuelSheet>).value;
    expect(sheet.rounds.map((r) => r.number), [1, 2]);
    expect(sheet.settledRounds, {1});
    expect(sheet.fixtureCounts, {1: 0, 2: 6});
    expect(
      PostgresFriendDuelSheetReader.roundsSql,
      contains('LEFT JOIN room_fixtures v'),
    );
  });

  test('a fixture is not settled while a prediction of the room has no '
      'stored score', () {
    const sql = PostgresFriendDuelSheetReader.roundsSql;
    expect(sql, contains('JOIN prediction.fixture_predictions fp'));
    expect(sql, contains('SELECT 1 FROM scoring.fixture_scores sm'));
  });

  test('the rounds, the scores and the finalists share one definition of the '
      "room's rounds", () {
    for (final sql in [
      PostgresFriendDuelSheetReader.roundsSql,
      PostgresFriendDuelSheetReader.scoresSql,
      PostgresFriendDuelSheetReader.finalistsSql,
    ]) {
      expect(sql, startsWith(PostgresFriendDuelSheetReader.roomRoundsCte));
    }
  });

  // NKtmd08
  test('a team room plays on one circle seat per team', () {
    expect(
      PostgresFriendDuelSheetReader.roomRoundsCte,
      contains("CASE WHEN d.mode = 'teams' THEN d.size / d.team_size"),
    );
  });

  // NKtlg05c
  test('a team room numbers every round, for the knockout', () {
    const sql = PostgresFriendDuelSheetReader.roomRoundsCte;
    expect(sql, contains("d.mode = 'teams' AS knockout"));
    expect(sql, contains('WHERE room.knockout OR n.round_no < room.size'));
    expect(
      sql,
      contains('WHERE NOT room.knockout AND n.round_no >= room.size'),
    );
  });

  test('the rounds are the rooms\' own days, apart from the head-to-head '
      'league', () {
    const sql = PostgresFriendDuelSheetReader.roomRoundsCte;
    expect(sql, isNot(contains('h2h_')));
    expect(sql, contains('gamification.friend_duel_days'));
    expect(sql, contains('HAVING count(*) >= 6'));
    expect(sql, contains('min(s.kickoff_at) > c.started_at'));
  });

  test('a corrupt seat row is a transient error', () async {
    final db = _FakeConnection([
      [
        {'user_id': 'x', 'slot': 0, 'joined_at': _at},
      ],
    ]);

    final result = await PostgresFriendDuelSheetReader(db).sheetOf(_room);

    final error = (result as Err<FriendDuelSheet>).error;
    expect(error.code, 'friend_duel.row_corrupt');
    expect(error.kind, ErrorKind.transient);
  });

  test('a failed query is returned as it is', () async {
    const failure = AppError.transient('db.unavailable', 'down');
    final db = _FakeConnection(const [], failure);

    final result = await PostgresFriendDuelSheetReader(db).sheetOf(_room);

    expect((result as Err<FriendDuelSheet>).error.code, 'db.unavailable');
  });

  test('finalistsOf reads each figure, with no rank kept as null', () async {
    final db = _FakeConnection([
      [_finalist(_first, rank: 3), _finalist(_second)],
    ]);

    final result = await PostgresFriendDuelSheetReader(
      db,
    ).finalistsOf(duel: _room, players: [_first, _second]);

    final finalists = (result as Ok<List<FriendDuelFinalist>>).value;
    expect(finalists.map((f) => f.monthlyRank), [3, null]);
    expect(finalists.first.finalPoints, 9);
    expect(finalists.first.finalPredicted, 6);
    expect(finalists.first.roomCorrect, 21);
    expect(db.parameters.single['user_ids'], [_first.value, _second.value]);
  });

  test('finalistsOf refuses a room with no round for its final', () async {
    final db = _FakeConnection([
      [_finalist(_first, finalRounds: 0)],
    ]);

    final result = await PostgresFriendDuelSheetReader(
      db,
    ).finalistsOf(duel: _room, players: [_first]);

    expect(
      (result as Err<List<FriendDuelFinalist>>).error.code,
      'friend_duel.final_round_missing',
    );
  });
}
