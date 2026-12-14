import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// NKtlg10c1
const _a = FriendDuelTeamId('a');
const _b = FriendDuelTeamId('b');
const _c = FriendDuelTeamId('c');
const _la = UserId('la');
const _lb = UserId('lb');
const _lc = UserId('lc');

UserId _p(int points) => UserId('p$points');

Map<FriendDuelTeamId, List<UserId>> _ok(
  Result<Map<FriendDuelTeamId, List<UserId>>> result,
) => switch (result) {
  Ok(:final value) => value,
  Err(:final error) => fail('unexpected error: ${error.code}'),
};

String _code(Result<Map<FriendDuelTeamId, List<UserId>>> result) =>
    switch (result) {
      Ok() => fail('expected an error'),
      Err(:final error) => error.code,
    };

void main() {
  const points = [90, 80, 70, 60, 50, 40, 30, 20, 10, 0];
  final players = [for (final value in points) _p(value)];
  final month = <UserId, int>{
    _la: 100,
    for (final value in points) _p(value): value,
  };

  Map<FriendDuelTeamId, List<UserId>> full(List<UserId> listed) => _ok(
    FriendDuelDistributionPolicy.distribute(
      leaders: {_a: _la, _b: _lb},
      players: listed,
      points: month,
      teamSize: 6,
    ),
  );

  test('a full room: close totals, leaders stay, everyone once', () {
    final squads = full(players);
    expect(squads[_a], [_la, _p(70), _p(60), _p(30), _p(20), _p(0)]);
    expect(squads[_b], [_lb, _p(90), _p(80), _p(50), _p(40), _p(10)]);
  });

  test('the order the players are listed in does not matter', () {
    expect(full(players.reversed.toList()), full(players));
  });

  test('head counts differ by one at most', () {
    final squads = _ok(
      FriendDuelDistributionPolicy.distribute(
        leaders: {_a: _la, _b: _lb, _c: _lc},
        players: [_p(9), _p(8), _p(7), _p(1)],
        points: {_p(9): 9, _p(8): 8, _p(7): 7, _p(1): 1},
        teamSize: 6,
      ),
    );
    expect(squads[_a], [_la, _p(9)]);
    expect(squads[_b], [_lb, _p(8)]);
    expect(squads[_c], [_lc, _p(7), _p(1)]);
  });

  test('rejects one team, a repeated player and too many players', () {
    String code(Map<FriendDuelTeamId, UserId> leaders, List<UserId> listed) =>
        _code(
          FriendDuelDistributionPolicy.distribute(
            leaders: leaders,
            players: listed,
            points: const {},
            teamSize: 6,
          ),
        );
    final two = {_a: _la, _b: _lb};
    for (final result in [
      code({_a: _la}, const []),
      code(two, [_p(1), _p(1)]),
      code(two, const [_la]),
      code(two, [for (var i = 0; i < 11; i++) _p(i)]),
    ]) {
      expect(result, 'friend_duel.invalid_distribution');
    }
  });
}
