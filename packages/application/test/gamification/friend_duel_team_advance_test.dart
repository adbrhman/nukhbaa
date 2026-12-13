import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'friend_duel_fakes.dart';

// NKtmd08
const _duelId = FriendDuelId('33333333-3333-3333-3333-333333333333');

String _p(int n) => 'aaaaaaaa-0000-0000-0000-${n.toString().padLeft(12, '0')}';

const _one = FriendDuelTeamId('eeeeeeee-0000-0000-0000-000000000001');
const _two = FriendDuelTeamId('eeeeeeee-0000-0000-0000-000000000002');

final _rosters = <FriendDuelTeamId, List<UserId>>{
  _one: [for (var i = 1; i <= 6; i++) UserId(_p(i))],
  _two: [for (var i = 7; i <= 12; i++) UserId(_p(i))],
};

/// Two teams of six, approved.
FriendDuel _running() {
  final created = FriendDuel.create(
    id: _duelId,
    groupId: const GroupId('11111111-1111-1111-1111-111111111111'),
    creatorId: UserId(_p(1)),
    name: 'Cup',
    size: 12,
    createdAt: DateTime.utc(2026, 12, 1),
    mode: FriendDuelMode.teams,
    teamSize: 6,
  );
  final full = (created as Ok<FriendDuel>).value.markFull();
  final approved = (full as Ok<FriendDuel>).value.approve(
    by: const UserId('00000000-0000-4000-8341-0000000000aa'),
    at: DateTime.utc(2026, 12, 5),
  );
  return (approved as Ok<FriendDuel>).value;
}

/// Rounds `1 .. settled` of the round-robin round and the final. Team two
/// outscores team one in the first round.
FriendDuelSheet _sheet(int settled) => FriendDuelSheet(
  members: const <H2hMember>[],
  rounds: [
    for (var n = 1; n <= 2; n++)
      H2hRoundRef(number: n, day: DateTime.utc(2026, 12, 5 + n)),
  ],
  lockedRounds: {for (var n = 1; n <= settled; n++) n},
  settledRounds: {for (var n = 1; n <= settled; n++) n},
  scores: [
    for (var i = 1; i <= 12; i++)
      H2hRoundScore(
        userId: UserId(_p(i)),
        round: 1,
        points: i <= 6 ? 1 : 5,
        exactCount: 0,
        predictedCount: 3,
      ),
  ],
  turns: const <int>[1],
);

final class _Sheets implements FriendDuelSheetReader {
  FriendDuelSheet sheet = _sheet(0);
  List<UserId> asked = const <UserId>[];

  @override
  Future<Result<FriendDuelSheet>> sheetOf(FriendDuel duel) async =>
      Result.ok(sheet);

  /// Team one's players score more in the final.
  @override
  Future<Result<List<FriendDuelFinalist>>> finalistsOf({
    required FriendDuel duel,
    required List<UserId> players,
  }) async {
    asked = players;
    return Result.ok([
      for (final player in players)
        FriendDuelFinalist(
          userId: player,
          finalPoints: _rosters[_one]!.contains(player) ? 9 : 3,
          finalPredicted: 3,
          roomCorrect: 0,
          monthlyRank: null,
        ),
    ]);
  }
}

final class _Teams implements FriendDuelTeamStore {
  _Teams(this.rooms);

  final InMemoryFriendDuelStore rooms;
  FriendDuelTeamId? champion;

  @override
  Future<Result<List<FriendDuelTeam>>> teamsOf(FriendDuelId duelId) async =>
      Result.ok([
        for (final (slot, id) in [_one, _two].indexed)
          FriendDuelTeam.fromStored(
            id: id,
            duelId: _duelId,
            leaderId: _rosters[id]!.first,
            name: 'Team $slot',
            slot: slot,
            createdAt: DateTime.utc(2026, 12, 2),
          ),
      ]);

  @override
  Future<Result<Map<FriendDuelTeamId, List<UserId>>>> rostersOf(
    FriendDuelId duelId,
  ) async => Result.ok(_rosters);

  @override
  Future<Result<FriendDuel>> finishTeamRoom({
    required FriendDuelId duelId,
    required FriendDuelTeamId champion,
  }) async {
    this.champion = champion;
    final finished = rooms.rooms.single.finish();
    rooms.rooms[0] = (finished as Ok<FriendDuel>).value;
    return Result.ok(rooms.rooms.single);
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

final class _Switches implements OwnerSwitches {
  @override
  Future<Result<bool>> isOn(OwnerSwitch which) async => const Result.ok(true);
}

({
  AdvanceFriendDuels useCase,
  InMemoryFriendDuelStore rooms,
  _Sheets sheets,
  _Teams teams,
})
_harness({bool withTeams = true}) {
  final rooms = InMemoryFriendDuelStore()..rooms.add(_running());
  final sheets = _Sheets();
  final teams = _Teams(rooms);
  return (
    useCase: AdvanceFriendDuels(
      store: rooms,
      sheets: sheets,
      switches: _Switches(),
      teams: withTeams ? teams : null,
    ),
    rooms: rooms,
    sheets: sheets,
    teams: teams,
  );
}

FriendDuelAdvanceRun _ok(Result<FriendDuelAdvanceRun> result) =>
    (result as Ok<FriendDuelAdvanceRun>).value;

void main() {
  test('an unsettled round-robin leaves the team room running', () async {
    final h = _harness();

    final run = _ok(await h.useCase());

    expect(run.failures, isEmpty);
    expect(run.finalsStarted, 0);
    expect(h.rooms.rooms.single.status, FriendDuelStatus.running);
  });

  test('the settled round-robin starts the final, and the settled final '
      'crowns a team', () async {
    final h = _harness();
    h.sheets.sheet = _sheet(1);

    final started = _ok(await h.useCase());
    expect(started.failures, isEmpty);
    expect(started.finalsStarted, 1);
    expect(started.finished, 0);
    expect(h.rooms.rooms.single.status, FriendDuelStatus.finalMatch);

    h.sheets.sheet = _sheet(2);
    final ended = _ok(await h.useCase());

    expect(ended.failures, isEmpty);
    expect(ended.finished, 1);
    expect(h.rooms.rooms.single.status, FriendDuelStatus.finished);
    // Team two led the table, so its players are asked first.
    expect(h.sheets.asked, [..._rosters[_two]!, ..._rosters[_one]!]);
    expect(h.teams.champion, _one);
  });

  test('without the team store the room is reported and stays', () async {
    final h = _harness(withTeams: false);
    h.sheets.sheet = _sheet(2);

    final run = _ok(await h.useCase());

    expect(run.failures[_duelId]?.code, 'friend_duel.teams_unavailable');
    expect(h.rooms.rooms.single.status, FriendDuelStatus.running);
  });
}
