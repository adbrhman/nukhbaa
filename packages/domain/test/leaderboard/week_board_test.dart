import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

const _u1 = '00000000-0000-4000-8000-000000000001';
const _u2 = '00000000-0000-4000-8000-000000000002';
const _u3 = '00000000-0000-4000-8000-000000000003';
const _u4 = '00000000-0000-4000-8000-000000000004';
const _p1 = '00000000-0000-4000-8100-000000000001';
const _p2 = '00000000-0000-4000-8100-000000000002';
const _p3 = '00000000-0000-4000-8100-000000000003';
const _p4 = '00000000-0000-4000-8100-000000000004';

final WeekWindow _week =
    (WeekWindow.tryParse('2026-12-07') as Ok<WeekWindow>).value;

const _names = {_p1: 'one', _p2: 'two', _p3: 'three', _p4: 'four'};

WeekPlayerTotals _line(
  String user,
  String participant,
  int points, {
  int exact = 0,
  int outcome = 0,
  int? decided,
  DateTime? joinedAt,
}) =>
    (WeekPlayerTotals.of(
              userId: UserId(user),
              participantId: ParticipantId(participant),
              totalPoints: points,
              fixturesScored: (decided ?? exact + outcome) + 1,
              exactCount: exact,
              decidedCount: decided ?? exact + outcome,
              outcomeCount: outcome,
              joinedAt: joinedAt,
            )
            as Ok<WeekPlayerTotals>)
        .value;

WeekBoard _rank(
  List<WeekPlayerTotals> totals, {
  Map<String, int> prior = const {},
}) =>
    (WeekBoard.rank(
              window: _week,
              totals: totals,
              displayNames: _names,
              priorPoints: prior,
            )
            as Ok<WeekBoard>)
        .value;

List<String> _order(WeekBoard board) => [
  for (final entry in board.entries) entry.userId.value,
];

void main() {
  group('WeekBoard order', () {
    test('the week\'s points come first', () {
      final board = _rank([
        _line(_u1, _p1, 3),
        _line(_u2, _p2, 9),
        _line(_u3, _p3, 5),
      ]);

      expect(_order(board), [_u2, _u3, _u1]);
      expect(board.entries.map((e) => e.rank), [1, 2, 3]);
    });

    test('level on points: exact scorelines, then right outcomes', () {
      final board = _rank([
        _line(_u1, _p1, 6, outcome: 3),
        _line(_u2, _p2, 6, exact: 1, outcome: 1),
        _line(_u3, _p3, 6, exact: 1, outcome: 2),
      ]);

      expect(_order(board), [_u3, _u2, _u1]);
    });

    test('level on the week: the points held before the week decide', () {
      final board = _rank(
        [
          _line(_u1, _p1, 6, exact: 1),
          _line(_u2, _p2, 6, exact: 1),
          _line(_u3, _p3, 6, exact: 1),
        ],
        prior: {_u1: 10, _u2: 40, _u3: 25},
      );

      expect(_order(board), [_u2, _u3, _u1]);
      expect(board.entries.map((e) => e.priorPoints), [40, 25, 10]);
    });

    test('a player with no points before the week holds zero', () {
      final board = _rank(
        [_line(_u1, _p1, 6, exact: 1), _line(_u2, _p2, 6, exact: 1)],
        prior: {_u2: 4},
      );

      expect(_order(board), [_u2, _u1]);
      expect(board.entries.last.priorPoints, 0);
    });

    test('the number of predictions made does not break a tie', () {
      // Same points, exact and outcome; _u1 made far more predictions, which
      // the month's board would count and the week's does not.
      final board = _rank(
        [
          _line(
            _u1,
            _p1,
            6,
            exact: 1,
            decided: 9,
            joinedAt: DateTime.utc(2026, 2),
          ),
          _line(
            _u2,
            _p2,
            6,
            exact: 1,
            decided: 2,
            joinedAt: DateTime.utc(2026, 1),
          ),
        ],
        prior: {_u1: 5, _u2: 5},
      );

      // Level on everything the crown looks at: the older account is first.
      expect(_order(board), [_u2, _u1]);
      expect(
        WeekBoard.levelForCrown(board.entries[0], board.entries[1]),
        isTrue,
      );
    });

    test('the older account goes first, an unknown age last', () {
      final board = _rank([
        _line(_u1, _p1, 6, joinedAt: DateTime.utc(2026, 5)),
        _line(_u2, _p2, 6),
        _line(_u3, _p3, 6, joinedAt: DateTime.utc(2026, 3)),
      ]);

      expect(_order(board), [_u3, _u1, _u2]);
      expect(board.entries.map((e) => e.rank), [1, 2, 3]);
    });

    test('players level on every step, age included, share a rank', () {
      final board = _rank([
        _line(_u2, _p2, 6),
        _line(_u1, _p1, 6),
        _line(_u3, _p3, 2),
      ]);

      // The user id only fixes the display order.
      expect(_order(board), [_u1, _u2, _u3]);
      expect(board.entries.map((e) => e.rank), [1, 1, 3]);
    });

    test('leaders are everyone level for the crown with the first place', () {
      final board = _rank(
        [
          _line(_u1, _p1, 6, exact: 1, joinedAt: DateTime.utc(2026, 1)),
          _line(_u2, _p2, 6, exact: 1, joinedAt: DateTime.utc(2026, 2)),
          _line(_u3, _p3, 6, exact: 1, joinedAt: DateTime.utc(2026, 3)),
          _line(_u4, _p4, 5, exact: 1),
        ],
        prior: {_u1: 8, _u2: 8, _u3: 7},
      );

      expect(board.leaders.map((e) => e.userId.value), [_u1, _u2]);
    });

    test('an empty week is an empty board with no leaders', () {
      final board = _rank(const []);

      expect(board.size, 0);
      expect(board.leaders, isEmpty);
    });

    test('names and pictures are read by participant, the rest by player', () {
      final result = WeekBoard.rank(
        window: _week,
        totals: [_line(_u1, _p1, 4, exact: 1, outcome: 1)],
        displayNames: const {_p1: 'one'},
        avatarUserIds: const {_p1: UserId(_u1)},
        avatarUpdatedAt: {_p1: DateTime.utc(2026, 12)},
      );

      final entry = (result as Ok<WeekBoard>).value.entries.single;
      expect(entry.displayName, 'one');
      expect(entry.hasAvatar, isTrue);
      expect(entry.accuracy, 0.5);
    });

    test('a player missing a name still renders', () {
      final result = WeekBoard.rank(
        window: _week,
        totals: [_line(_u1, _p1, 4)],
        displayNames: const {},
      );

      expect((result as Ok<WeekBoard>).value.entries.single.displayName, '?');
    });

    test('a player listed twice is refused, not merged', () {
      final result = WeekBoard.rank(
        window: _week,
        totals: [_line(_u1, _p1, 4), _line(_u1, _p2, 2)],
        displayNames: _names,
      );

      expect(
        result,
        isA<Err<WeekBoard>>().having(
          (err) => err.error.code,
          'code',
          'week_board.duplicate_user',
        ),
      );
    });

    test('impossible totals are refused', () {
      final result = WeekPlayerTotals.of(
        userId: const UserId(_u1),
        participantId: const ParticipantId(_p1),
        totalPoints: 1,
        fixturesScored: 1,
        exactCount: 1,
        decidedCount: 2,
      );

      expect(result, isA<Err<WeekPlayerTotals>>());
    });
  });
}
