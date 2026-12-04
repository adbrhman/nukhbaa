import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

const _a = '00000000-0000-4000-8414-00000000000a';
const _b = '00000000-0000-4000-8414-00000000000b';
const _c = '00000000-0000-4000-8414-00000000000c';
const _d = '00000000-0000-4000-8414-00000000000d';

// A player has one participant in every month: the same player, two ids.
const _aNov = '00000000-0000-4000-8514-00000000000a';
const _aDec = '00000000-0000-4000-8614-00000000000a';
const _bNov = '00000000-0000-4000-8514-00000000000b';
const _bDec = '00000000-0000-4000-8614-00000000000b';
const _cNov = '00000000-0000-4000-8514-00000000000c';
const _dDec = '00000000-0000-4000-8614-00000000000d';

const _fNov29 = 'c4140000-0000-4000-8000-000000000029';
const _fNov30 = 'c4140000-0000-4000-8000-000000000030';
const _fDec02 = 'c4140000-0000-4000-8000-000000000102';
const _fDec08 = 'c4140000-0000-4000-8000-000000000108';
const _fDec14 = 'c4140000-0000-4000-8000-000000000114';

final WeekWindow _firstOfDecember =
    (WeekWindow.tryParse('2026-11-30') as Ok<WeekWindow>).value;
final WeekWindow _secondOfDecember =
    (WeekWindow.tryParse('2026-12-07') as Ok<WeekWindow>).value;

/// In-memory [WeekFixtureReader]: fixtures with a kickoff, selected by the
/// span exactly as the Postgres adapter selects them.
final class _Kickoffs implements WeekFixtureReader {
  final Map<String, DateTime> kickoffs = {};
  final List<WeekSpan> calls = [];
  AppError? failure;

  @override
  Future<Result<List<FixtureRef>>> fixturesBetween({
    required DateTime fromAt,
    required DateTime toAt,
  }) async {
    calls.add((fromAt: fromAt, toAt: toAt));
    final scripted = failure;
    if (scripted != null) {
      return Result.err(scripted);
    }
    return Result.ok([
      for (final entry in kickoffs.entries)
        if (!entry.value.isBefore(fromAt) && entry.value.isBefore(toAt))
          FixtureRef(entry.key),
    ]);
  }
}

final class _Row {
  const _Row(this.fixture, this.user, this.participant, this.points);

  final String fixture;
  final String user;
  final String participant;
  final int points;
}

/// In-memory [WeekTotalsReader]: sums the seeded scores **by player** and
/// names the participant of the player's latest fixture, as the adapter must.
final class _Scores implements WeekTotalsReader {
  _Scores(this._kickoffs);

  final _Kickoffs _kickoffs;
  final List<_Row> rows = [];

  @override
  Future<Result<List<WeekPlayerTotals>>> totalsByUser(
    List<FixtureRef> fixtures,
  ) async {
    final wanted = {for (final fixture in fixtures) fixture.value};
    final byUser = <String, List<_Row>>{};
    for (final row in rows) {
      if (wanted.contains(row.fixture)) {
        byUser.putIfAbsent(row.user, () => []).add(row);
      }
    }
    final out = <WeekPlayerTotals>[];
    for (final entry in byUser.entries) {
      final lines = entry.value;
      final latest = lines.reduce(
        (a, b) =>
            _kickoffs.kickoffs[b.fixture]!.isAfter(
              _kickoffs.kickoffs[a.fixture]!,
            )
            ? b
            : a,
      );
      out.add(
        (WeekPlayerTotals.of(
                  userId: UserId(entry.key),
                  participantId: ParticipantId(latest.participant),
                  totalPoints: lines.fold(0, (sum, line) => sum + line.points),
                  fixturesScored: lines.length,
                  exactCount: 0,
                  decidedCount: lines.length,
                )
                as Ok<WeekPlayerTotals>)
            .value,
      );
    }
    return Result.ok(out);
  }
}

final class _Participants implements ParticipantReader {
  @override
  Future<Result<Participant?>> findParticipantById(ParticipantId id) async =>
      const Result.ok(null);

  @override
  Future<Result<Map<String, String>>> findDisplayNames(
    List<ParticipantId> ids,
  ) async => Result.ok({for (final id in ids) id.value: 'n-${id.value}'});

  @override
  Future<Result<Map<String, ParticipantAvatarRef>>> findAvatarRefs(
    List<ParticipantId> ids,
  ) async => const Result.ok({});
}

/// The scenario: 30 November to 6 December, the first week of December.
///
/// * `_fNov29` (a Sunday in November) and `_fNov30` (Monday, in the week)
///   are November fixtures; `_fDec02` is a December fixture; `_fDec08` and
///   `_fDec14` come after the first week.
/// * Each player scored in November under one participant and in December
///   under another.
({_Kickoffs kickoffs, _Scores scores, WeekFinalBoard board}) _scenario() {
  final kickoffs = _Kickoffs()
    ..kickoffs.addAll({
      _fNov29: DateTime.utc(2026, 11, 29, 12),
      _fNov30: DateTime.utc(2026, 11, 30, 12),
      _fDec02: DateTime.utc(2026, 12, 2, 12),
      _fDec08: DateTime.utc(2026, 12, 8, 12),
      _fDec14: DateTime.utc(2026, 12, 14, 12),
    });
  final scores = _Scores(kickoffs)
    ..rows.addAll(const [
      // November before the week: B far ahead, and C only played here.
      _Row(_fNov29, _a, _aNov, 2),
      _Row(_fNov29, _b, _bNov, 6),
      _Row(_fNov29, _c, _cNov, 9),
      // 30 November: in the week and also November.
      _Row(_fNov30, _a, _aNov, 3),
      _Row(_fNov30, _b, _bNov, 1),
      // 2 December.
      _Row(_fDec02, _a, _aDec, 1),
      _Row(_fDec02, _b, _bDec, 3),
      // After the week: counts for no one in it.
      _Row(_fDec14, _d, _dDec, 50),
    ]);
  final board = WeekFinalBoard(
    weekFixtureReader: kickoffs,
    weekTotalsReader: scores,
    participantReader: _Participants(),
  );
  return (kickoffs: kickoffs, scores: scores, board: board);
}

void main() {
  group('a week across two months', () {
    test(
      'ranks each player once, over the fixtures kicking off in it',
      () async {
        final s = _scenario();

        final result = await s.board.board(_firstOfDecember);
        final week = (result as Ok<WeekBoard>).value;

        // A and B both have 4 in the week; C and D never played in it.
        expect(week.entries.map((e) => e.userId.value), [_b, _a]);
        expect(week.entries.map((e) => e.points), [4, 4]);
        expect(week.entries.map((e) => e.fixturesScored), [2, 2]);
      },
    );

    test('shows the player under the latest month\'s participant', () async {
      final s = _scenario();

      final week =
          ((await s.board.board(_firstOfDecember)) as Ok<WeekBoard>).value;

      expect(week.entries.map((e) => e.participantId.value), [_bDec, _aDec]);
      expect(week.entries.map((e) => e.displayName), ['n-$_bDec', 'n-$_aDec']);
    });

    test('a tie on the week goes to the points of the month before', () async {
      final s = _scenario();

      final week =
          ((await s.board.board(_firstOfDecember)) as Ok<WeekBoard>).value;

      // November in full, 30 November included: A 2 + 3, B 6 + 1.
      expect(week.entries.map((e) => e.priorPoints), [7, 5]);
      expect(week.entries.first.userId.value, _b);
      expect(week.leaders.map((e) => e.userId.value), [_b]);
    });

    test('reads the week and then the whole of the month before', () async {
      final s = _scenario();

      await s.board.board(_firstOfDecember);

      expect(s.kickoffs.calls, [
        (
          fromAt: DateTime.utc(2026, 11, 29, 21),
          toAt: DateTime.utc(2026, 12, 6, 21),
        ),
        (
          fromAt: DateTime.utc(2026, 10, 31, 21),
          toAt: DateTime.utc(2026, 11, 30, 21),
        ),
      ]);
    });

    test('the first of the month later reads the month so far', () async {
      final s = _scenario();
      s.scores.rows.addAll(const [
        _Row(_fDec08, _a, _aDec, 2),
        _Row(_fDec08, _b, _bDec, 2),
      ]);

      final week =
          ((await s.board.board(_secondOfDecember)) as Ok<WeekBoard>).value;

      // Level at 2 in the week; 2 December is the only fixture before it in
      // December (A 1, B 3), 30 November's Riyadh day being November's.
      expect(week.entries.map((e) => e.userId.value), [_b, _a]);
      expect(week.entries.map((e) => e.priorPoints), [3, 1]);
      expect(s.kickoffs.calls.last, (
        fromAt: DateTime.utc(2026, 11, 30, 21),
        toAt: DateTime.utc(2026, 12, 6, 21),
      ));
    });

    test(
      'a week nobody was scored in is empty and reads no tie-break',
      () async {
        final s = _scenario();

        final week =
            ((await s.board.board(_secondOfDecember)) as Ok<WeekBoard>).value;

        expect(week.size, 0);
        expect(s.kickoffs.calls, hasLength(1));
      },
    );

    test('top never cuts a tie for first place', () async {
      final kickoffs = _Kickoffs()
        ..kickoffs[_fDec08] = DateTime.utc(2026, 12, 8);
      final scores = _Scores(kickoffs)
        ..rows.addAll(const [
          _Row(_fDec08, _a, _aDec, 5),
          _Row(_fDec08, _b, _bDec, 5),
          _Row(_fDec08, _c, _cNov, 5),
          _Row(_fDec08, _d, _dDec, 1),
        ]);
      final board = WeekFinalBoard(
        weekFixtureReader: kickoffs,
        weekTotalsReader: scores,
        participantReader: _Participants(),
      );

      final one =
          ((await board.top(_secondOfDecember, limit: 1))
                  as Ok<List<WeekBoardEntry>>)
              .value;
      final four =
          ((await board.top(_secondOfDecember, limit: 4))
                  as Ok<List<WeekBoardEntry>>)
              .value;

      // Three players are level for the crown: a limit of 1 keeps them all.
      expect(one, hasLength(3));
      expect(four, hasLength(4));
    });

    test('a failed read is passed on, never thrown', () async {
      final s = _scenario();
      s.kickoffs.failure = const AppError.transient('db.down', 'down');

      final result = await s.board.board(_firstOfDecember);

      expect(
        result,
        isA<Err<WeekBoard>>().having(
          (err) => err.error.kind,
          'kind',
          ErrorKind.transient,
        ),
      );
    });
  });
}
