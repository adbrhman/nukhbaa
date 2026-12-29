import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'friend_duel_fakes.dart';

const _first = FriendDuelId('33333333-3333-3333-3333-333333333333');
const _other = FriendDuelId('44444444-4444-4444-4444-444444444444');

String _p(int n) => 'aaaaaaaa-0000-0000-0000-${n.toString().padLeft(12, '0')}';

FriendDuel _running(FriendDuelId id) {
  final created = FriendDuel.create(
    id: id,
    groupId: const GroupId('11111111-1111-1111-1111-111111111111'),
    creatorId: UserId(_p(1)),
    name: 'Friday Duel',
    size: 10,
    createdAt: DateTime.utc(2026, 12, 1),
  );
  final full = ((created as Ok<FriendDuel>).value.markFull() as Ok<FriendDuel>);
  final approved = full.value.approve(
    by: const UserId('00000000-0000-4000-8341-0000000000aa'),
    at: DateTime.utc(2026, 12, 5),
  );
  return (approved as Ok<FriendDuel>).value;
}

/// Rounds `1 .. settled` are locked and settled. A player's points in each are
/// his number, so player 10 leads the table and player 9 is second.
FriendDuelSheet _sheet(int settled) => FriendDuelSheet(
  members: [
    for (var i = 1; i <= 10; i++)
      H2hMember(
        userId: UserId(_p(i)),
        slot: i - 1,
        joinedAt: DateTime.utc(2026, 12, 1, i),
      ),
  ],
  rounds: [
    for (var n = 1; n <= 10; n++)
      H2hRoundRef(number: n, day: DateTime.utc(2026, 12, 5 + n)),
  ],
  lockedRounds: {for (var n = 1; n <= settled; n++) n},
  settledRounds: {for (var n = 1; n <= settled; n++) n},
  scores: [
    for (var n = 1; n <= settled; n++)
      for (var i = 1; i <= 10; i++)
        H2hRoundScore(
          userId: UserId(_p(i)),
          round: n,
          points: i,
          exactCount: 0,
          predictedCount: 3,
        ),
  ],
);

final class _Sheets implements FriendDuelSheetReader {
  final Map<FriendDuelId, FriendDuelSheet> sheets = {};
  List<UserId> players = const <UserId>[];

  @override
  Future<Result<FriendDuelSheet>> sheetOf(FriendDuel duel) async {
    final sheet = sheets[duel.id];
    return sheet == null
        ? const Result.err(AppError.transient('db.down', 'down'))
        : Result.ok(sheet);
  }

  /// The second of the table wins the final.
  @override
  Future<Result<List<FriendDuelFinalist>>> finalistsOf({
    required FriendDuel duel,
    required List<UserId> players,
  }) async {
    this.players = players;
    return Result.ok([
      for (var i = 0; i < players.length; i++)
        FriendDuelFinalist(
          userId: players[i],
          finalPoints: i == 0 ? 3 : 9,
          finalPredicted: 3,
          roomCorrect: 0,
          monthlyRank: null,
        ),
    ]);
  }
}

/// The `friend_duels` switch, on unless a test says otherwise.
final class _Switches implements OwnerSwitches {
  Result<bool> answer = const Result.ok(true);
  final List<OwnerSwitch> read = [];

  @override
  Future<Result<bool>> isOn(OwnerSwitch which) async {
    read.add(which);
    return answer;
  }
}

({
  AdvanceFriendDuels useCase,
  InMemoryFriendDuelStore store,
  _Sheets sheets,
  _Switches switches,
})
_harness(Map<FriendDuelId, int?> settledByRoom) {
  final store = InMemoryFriendDuelStore();
  final sheets = _Sheets();
  final switches = _Switches();
  for (final entry in settledByRoom.entries) {
    store.rooms.add(_running(entry.key));
    store.players[entry.key.value] = [for (var i = 1; i <= 10; i++) _p(i)];
    final settled = entry.value;
    if (settled != null) {
      sheets.sheets[entry.key] = _sheet(settled);
    }
  }
  return (
    useCase: AdvanceFriendDuels(
      store: store,
      sheets: sheets,
      switches: switches,
    ),
    store: store,
    sheets: sheets,
    switches: switches,
  );
}

FriendDuelAdvanceRun _ok(Result<FriendDuelAdvanceRun> result) =>
    (result as Ok<FriendDuelAdvanceRun>).value;

final class _Days implements FriendDuelDayStore {
  _Days(this.answer);

  final Result<int> answer;
  int calls = 0;

  @override
  Future<Result<int>> lockDue() async {
    calls++;
    return answer;
  }
}

void main() {
  test('the round days are kept even with the switch off', () async {
    final days = _Days(const Result.ok(1));
    final switches = _Switches()..answer = const Result.ok(false);

    final result = await AdvanceFriendDuels(
      store: _harness({}).store,
      sheets: _Sheets(),
      switches: switches,
      days: days,
    )();

    expect(result, isA<Ok<FriendDuelAdvanceRun>>());
    expect(days.calls, 1);
  });

  test('days that cannot be kept hold the run and are returned', () async {
    const error = AppError.transient('db.down', 'Down');

    final result = await AdvanceFriendDuels(
      store: _harness({}).store,
      sheets: _Sheets(),
      switches: _Switches(),
      days: _Days(const Result.err(error)),
    )();

    expect((result as Err<FriendDuelAdvanceRun>).error, error);
  });

  test('a room with an unsettled round-robin round stays running', () async {
    final h = _harness({_first: 8});

    final run = _ok(await h.useCase());

    expect(run.finalsStarted, 0);
    expect(h.store.rooms.single.status, FriendDuelStatus.running);
  });

  test('a settled round-robin starts the final, and the settled final '
      'finishes the room with its winner', () async {
    final h = _harness({_first: 9});

    final started = _ok(await h.useCase());
    expect(started.finalsStarted, 1);
    expect(started.finished, 0);
    expect(h.store.rooms.single.status, FriendDuelStatus.finalMatch);

    h.sheets.sheets[_first] = _sheet(10);
    final ended = _ok(await h.useCase());

    expect(ended.finalsStarted, 0);
    expect(ended.finished, 1);
    expect(h.store.rooms.single.status, FriendDuelStatus.finished);
    expect(h.sheets.players, [UserId(_p(10)), UserId(_p(9))]);
    expect(h.store.champions[_first.value], _p(9));
  });

  test(
    'one room that fails is reported and the next one still moves',
    () async {
      final h = _harness({_first: null, _other: 10});

      final run = _ok(await h.useCase());

      expect(run.failures.keys, [_first]);
      expect(run.failures[_first]?.code, 'db.down');
      expect(run.finalsStarted, 1);
      expect(run.finished, 1);
    },
  );

  // NKfdl15b
  test('with the switch off no room moves, and on again it does', () async {
    final h = _harness({_first: 10});
    h.switches.answer = const Result.ok(false);

    final held = _ok(await h.useCase());

    expect(held.finalsStarted, 0);
    expect(held.finished, 0);
    expect(h.store.rooms.single.status, FriendDuelStatus.running);
    expect(h.store.champions, isEmpty);
    expect(h.switches.read, [OwnerSwitch.friendDuels]);

    h.switches.answer = const Result.ok(true);
    final moved = _ok(await h.useCase());

    expect(moved.finished, 1);
    expect(h.store.rooms.single.status, FriendDuelStatus.finished);
  });

  test('a switch that cannot be read holds the run and is returned', () async {
    final h = _harness({_first: 10});
    h.switches.answer = const Result.err(AppError.transient('db.down', 'down'));

    final result = await h.useCase();

    expect((result as Err<FriendDuelAdvanceRun>).error.code, 'db.down');
    expect(h.store.rooms.single.status, FriendDuelStatus.running);
  });

  test('a failed listing is returned as it is', () async {
    final h = _harness({_first: 10});
    h.store.failFindWith = const AppError.transient('db.down', 'down');

    final result = await h.useCase();

    expect((result as Err<FriendDuelAdvanceRun>).error.code, 'db.down');
  });
}
