import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/gamification/postgres_friend_duel_store.dart';
import 'package:infrastructure/src/gamification/postgres_friend_duel_tie_store.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// NKtlg05a
typedef _Rows = List<Map<String, dynamic>>;

const _duelId = FriendDuelId('d0000000-0000-4000-8000-000000000001');
const _tieId = FriendDuelTieId('c0000000-0000-4000-8000-000000000001');
const _byeId = FriendDuelTieId('c0000000-0000-4000-8000-000000000002');
final _at = DateTime.utc(2026, 12, 20, 9);

FriendDuelTeamId _team(int i) =>
    FriendDuelTeamId('e0000000-0000-4000-8000-00000000000$i');

Map<String, dynamic> _room({DateTime? suspendedAt}) => {
  'id': _duelId.value,
  'group_id': '90000000-0000-4000-8000-000000000001',
  'creator_id': 'a0000000-0000-4000-8000-000000000001',
  'name': 'Cup',
  'size': 18,
  'mode': 'teams',
  'team_size': 6,
  'status': 'running',
  'approved_by': 'f0000000-0000-4000-8000-00000000000f',
  'approved_at': DateTime.utc(2026, 12, 15),
  'suspended_at': suspendedAt,
  'deleted_at': null,
  'created_at': DateTime.utc(2026, 12, 14),
};

Map<String, dynamic> _row({int? legNo, int? first, int? second}) => {
  'id': _tieId.value,
  'stage': 1,
  'place': 0,
  'first_team_id': _team(1).value,
  'second_team_id': _team(2).value,
  'winner_team_id': null,
  'decided_by': null,
  'leg_no': legNo,
  'round_no': legNo,
  'host_team_id': legNo == null ? null : _team(legNo).value,
  'first_points': first,
  'second_points': second,
};

/// Answers each query with the next scripted rows (none once they run out),
/// recording what was asked. The SQL itself needs a real database; the
/// schema it writes to is tested by `supabase/tests/0244`.
final class _FakeConnection implements PostgresConnection {
  _FakeConnection([this._responses = const []]);

  final List<_Rows> _responses;
  int transactions = 0;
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
    return Result.ok(index < _responses.length ? _responses[index] : []);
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

String _code<T>(Result<T> result) => (result as Err<T>).error.code;

List<FriendDuelTie> _stage() => [
  FriendDuelTie(
    id: _tieId,
    stage: 1,
    place: 0,
    firstTeamId: _team(1),
    secondTeamId: _team(2),
    legs: [
      FriendDuelTieLeg(legNo: 1, roundNo: 1, hostTeamId: _team(1)),
      FriendDuelTieLeg(legNo: 2, roundNo: 2, hostTeamId: _team(2)),
    ],
  ),
  FriendDuelTie(
    id: _byeId,
    stage: 1,
    place: 1,
    firstTeamId: _team(3),
    secondTeamId: null,
    winnerTeamId: _team(3),
    decidedBy: FriendDuelTieDecidedBy.bye,
  ),
];

void main() {
  test('tiesOf groups the legs under their tie', () async {
    final db = _FakeConnection([
      [_row(legNo: 1, first: 4, second: 2), _row(legNo: 2)],
    ]);

    final result = await PostgresFriendDuelTieStore(db).tiesOf(_duelId);

    final tie = (result as Ok<List<FriendDuelTie>>).value.single;
    expect(tie.secondTeamId, _team(2));
    expect(tie.winnerTeamId, isNull);
    expect(tie.legs.map((leg) => leg.isSettled), [true, false]);
    expect(tie.legs.first.firstPoints, 4);
  });

  test('addStage writes the ties and their legs under the lock', () async {
    final db = _FakeConnection([
      [_room()],
    ]);

    final result = await PostgresFriendDuelTieStore(
      db,
    ).addStage(duelId: _duelId, ties: _stage(), at: _at);

    expect(result, isA<Ok<void>>());
    expect(db.transactions, 1);
    expect(db.sqls, [
      PostgresFriendDuelStore.lockSql,
      PostgresFriendDuelTieStore.stageSql,
      PostgresFriendDuelTieStore.insertTieSql,
      PostgresFriendDuelTieStore.insertLegSql,
      PostgresFriendDuelTieStore.insertLegSql,
      PostgresFriendDuelTieStore.insertTieSql,
    ]);
    expect(db.parameters.last['decided_by'], 'bye');
    expect(db.parameters.last['decided_at'], _at);
  });

  test('a drawn stage and a suspended room are refused', () async {
    final drawn = _FakeConnection([
      [_room()],
      [
        {'drawn': 1},
      ],
    ]);
    final suspended = _FakeConnection([
      [_room(suspendedAt: _at)],
    ]);

    expect(
      _code(
        await PostgresFriendDuelTieStore(
          drawn,
        ).addStage(duelId: _duelId, ties: _stage(), at: _at),
      ),
      'friend_duel.stage_exists',
    );
    expect(
      _code(
        await PostgresFriendDuelTieStore(
          suspended,
        ).addStage(duelId: _duelId, ties: _stage(), at: _at),
      ),
      'friend_duel.suspended',
    );
    expect(suspended.sqls, hasLength(1));
  });

  test('a leg and a winner are written once', () async {
    final written = _FakeConnection([
      [
        {'duel_id': _duelId.value},
      ],
      [_room()],
      [
        {'leg_no': 1},
      ],
    ]);
    final repeated = _FakeConnection([
      [
        {'duel_id': _duelId.value},
      ],
      [_room()],
    ]);

    final settled = await PostgresFriendDuelTieStore(written).settleLeg(
      tieId: _tieId,
      legNo: 1,
      firstPoints: 4,
      secondPoints: 2,
      at: _at,
    );
    final again = await PostgresFriendDuelTieStore(repeated).decideTie(
      tieId: _tieId,
      winner: _team(1),
      decidedBy: FriendDuelTieDecidedBy.aggregate,
      at: _at,
    );

    expect(settled, isA<Ok<void>>());
    expect(_code(again), 'friend_duel.tie_decided');
    expect(repeated.parameters.last['decided_by'], 'aggregate');
  });

  test('the database refusals become typed errors', () {
    expect(
      PostgresFriendDuelTieStore.refusalOf('friend_duel_ties_place_uniq')?.code,
      'friend_duel.stage_exists',
    );
    expect(
      PostgresFriendDuelTieStore.refusalOf(
        'friend_duel_tie_legs_round_order',
      )?.code,
      'friend_duel.tie_refused',
    );
    expect(PostgresFriendDuelTieStore.refusalOf(null), isNull);
  });
}
