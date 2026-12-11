/// Reading a month's groups (tmo03a, 2026-12-10): [H2hMonthBook.load] reads
/// the groups' sheets a few at a time instead of one after another, and the
/// book it puts together is the one the reads in order made.
library;

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'h2h_fakes.dart';

final _november = DateTime.utc(2026, 11);

H2hLeagueId _league(int number) => H2hLeagueId(
  '33333333-3333-4333-8333-${number.toString().padLeft(12, '0')}',
);

List<H2hLeagueId> _leagues(int count) => [
  for (var number = 1; number <= count; number++) _league(number),
];

/// A sheet no other group's equals: its one settled round is [number].
H2hGroupSheet _sheet(int number) => H2hGroupSheet(
  members: const <H2hMember>[],
  scores: const <H2hRoundScore>[],
  settledRounds: <int>{number},
  voidRounds: const <int>{},
);

FakeH2hLeagueStore _month(int groups) {
  final leagues = FakeH2hLeagueStore();
  leagues.drawn[_november] = [
    for (var number = 1; number <= groups; number++)
      H2hDrawnGroup(
        leagueId: _league(number),
        group: H2hDrawGroup(
          division: H2hDivision.first,
          groupIndex: number - 1,
          seats: const <H2hDrawSeat>[],
        ),
      ),
  ];
  return leagues;
}

/// Answers after a short wait, and counts how many reads overlap.
final class _OverlapSheets implements H2hSheetReader {
  _OverlapSheets({this.failOn});

  final H2hLeagueId? failOn;
  final List<H2hLeagueId> asked = <H2hLeagueId>[];
  int _running = 0;
  int peak = 0;

  @override
  Future<Result<H2hGroupSheet>> sheetOf({
    required H2hLeagueId leagueId,
    required List<H2hRound> rounds,
  }) async {
    asked.add(leagueId);
    _running++;
    if (_running > peak) {
      peak = _running;
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
    _running--;
    if (leagueId == failOn) {
      return const Result.err(
        AppError.transient('test.sheet_down', 'sheet down'),
      );
    }
    return Result.ok(_sheet(int.parse(leagueId.value.substring(24))));
  }

  @override
  Future<Result<Map<UserId, int>>> activeDaysOf(DateTime monthStart) async =>
      Result.ok(<UserId, int>{});
}

void main() {
  test('reads every group a few at a time and keeps each sheet', () async {
    final reader = _OverlapSheets();

    final result = await H2hMonthBook.load(
      leagues: _month(10),
      reader: reader,
      monthStart: _november,
      rounds: const <H2hRound>[],
    );

    expect(result, isA<Ok<H2hMonthBook>>());
    final book = (result as Ok<H2hMonthBook>).value;
    expect(reader.asked, hasLength(10));
    expect(reader.asked.toSet(), _leagues(10).toSet());
    expect(reader.peak, greaterThan(1));
    expect(reader.peak, lessThanOrEqualTo(H2hMonthBook.concurrentReads));
    for (var number = 1; number <= 10; number++) {
      expect(book.sheets[_league(number)]!.settledRounds, {number});
    }
    expect(book.sheets.keys.toList(), _leagues(10));
    expect(book.groups.map((group) => group.leagueId).toList(), _leagues(10));
  });

  test('a sheet already read is reused and not read again', () async {
    final reader = _OverlapSheets();
    final mine = _sheet(99);

    final result = await H2hMonthBook.load(
      leagues: _month(6),
      reader: reader,
      monthStart: _november,
      rounds: const <H2hRound>[],
      known: {_league(3): mine},
    );

    final book = (result as Ok<H2hMonthBook>).value;
    expect(reader.asked, hasLength(5));
    expect(reader.asked, isNot(contains(_league(3))));
    expect(book.sheets[_league(3)], same(mine));
    expect(book.sheets.keys.toList(), _leagues(6));
  });

  test('a group that fails fails the book with its error', () async {
    final reader = _OverlapSheets(failOn: _league(4));

    final result = await H2hMonthBook.load(
      leagues: _month(10),
      reader: reader,
      monthStart: _november,
      rounds: const <H2hRound>[],
    );

    expect(result, isA<Err<H2hMonthBook>>());
    expect((result as Err<H2hMonthBook>).error.code, 'test.sheet_down');
    expect(reader.asked.length, lessThan(10));
  });

  test('a month of fewer groups than readers, or none, is read', () async {
    final two = _OverlapSheets();
    final none = _OverlapSheets();

    final twoResult = await H2hMonthBook.load(
      leagues: _month(2),
      reader: two,
      monthStart: _november,
      rounds: const <H2hRound>[],
    );
    final noneResult = await H2hMonthBook.load(
      leagues: _month(0),
      reader: none,
      monthStart: _november,
      rounds: const <H2hRound>[],
    );

    expect((twoResult as Ok<H2hMonthBook>).value.sheets, hasLength(2));
    expect(two.peak, 2);
    expect((noneResult as Ok<H2hMonthBook>).value.sheets, isEmpty);
    expect(none.asked, isEmpty);
  });
}
