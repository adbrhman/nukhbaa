import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

T _ok<T>(Result<T> result) => switch (result) {
  Ok<T>(:final value) => value,
  Err<T>(:final error) => fail('unexpected error: ${error.code}'),
};

String _code<T>(Result<T> result) => switch (result) {
  Ok<T>() => fail('expected an error'),
  Err<T>(:final error) => error.code,
};

const _a = FriendDuelTeamId('a');
const _b = FriendDuelTeamId('b');
const _c = FriendDuelTeamId('c');

FriendDuelBalance _assess(Map<FriendDuelTeamId, List<int>> points) =>
    _ok(FriendDuelBalancePolicy.assess(points));

void main() {
  test('the weakest average as a share of the strongest', () {
    final balance = _assess({
      _a: [10, 10],
      _b: [20, 20],
      _c: [15, 15],
    });
    expect(balance.percent, 50);
    expect(balance.weakest, _a);
    expect(balance.strongest, _b);
  });

  test('averages, not totals, when the teams differ in size', () {
    final balance = _assess({
      _a: [10, 10, 10],
      _b: [10, 10],
    });
    expect(balance.percent, 100);
  });

  test('80 is balanced, just below it is not', () {
    final level = _assess({
      _a: [80],
      _b: [100],
    });
    expect(level.percent, 80);
    expect(level.isUnbalanced, isFalse);

    final below = _assess({
      _a: [799],
      _b: [1000],
    });
    expect(below.percent, 79);
    expect(below.isUnbalanced, isTrue);
  });

  test('no points anywhere is level; one team without any is 0', () {
    expect(
      _assess({
        _a: [0],
        _b: [0],
      }).percent,
      100,
    );
    expect(
      _assess({
        _a: [0],
        _b: [1],
      }).percent,
      0,
    );
  });

  test('an unbalanced room starts only when confirmed', () {
    final uneven = _assess({
      _a: [1],
      _b: [10],
    });
    expect(
      _code(
        FriendDuelBalancePolicy.checkStart(balance: uneven, confirmed: false),
      ),
      'friend_duel.unbalanced_not_confirmed',
    );
    expect(
      FriendDuelBalancePolicy.checkStart(balance: uneven, confirmed: true),
      isA<Ok<void>>(),
    );

    final even = _assess({
      _a: [10],
      _b: [10],
    });
    expect(
      FriendDuelBalancePolicy.checkStart(balance: even, confirmed: false),
      isA<Ok<void>>(),
    );
  });

  test('rejects one team, an empty team and negative points', () {
    final bad = <Map<FriendDuelTeamId, List<int>>>[
      {
        _a: [1],
      },
      {
        _a: [1],
        _b: [],
      },
      {
        _a: [1],
        _b: [-1],
      },
    ];
    for (final points in bad) {
      expect(
        _code(FriendDuelBalancePolicy.assess(points)),
        'friend_duel.invalid_balance',
      );
    }
  });
}
