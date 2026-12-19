import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

/// The player export's month pick on the challenge rooms, across the new
/// year (437). A room belongs to the month it was made in, read on the
/// Riyadh clock: one made at 00:30 on 1 January 2027 (21:30 UTC on 31
/// December) is a January room, and January 2026 is another month than
/// January 2027.
final class _NoLeagues implements H2hLeagueStore {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError('unused');
}

final class _NoRounds implements H2hRoundStore {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError('unused');
}

final class _NoSheets implements H2hSheetReader {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError('unused');
}

final class _NoMoves implements H2hSeatMoveStore {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError('unused');
}

final class _NoProfiles implements WeeklyLeagueProfileReader {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError('unused');
}

final class _NoPoints implements PlayerPointsReader {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError('unused');
}

final class _EmptyRooms implements FriendDuelSheetReader {
  @override
  Future<Result<FriendDuelSheet>> sheetOf(FriendDuel duel) async => Result.ok(
    const FriendDuelSheet(
      members: [],
      rounds: [],
      lockedRounds: {},
      settledRounds: {},
      scores: [],
    ),
  );

  @override
  Future<Result<List<FriendDuelFinalist>>> finalistsOf({
    required FriendDuel duel,
    required List<UserId> players,
  }) async => throw StateError('unused');
}

void main() {
  const user = UserId('88888888-8888-4888-8888-888888888888');

  PlayerExportRoomRef room(String n, String name, DateTime createdAt) => (
    duelId: '33333333-3333-4333-8333-00000000000$n',
    room: name,
    group: 'g',
    createdAt: createdAt,
  );

  final rooms = <PlayerExportRoomRef>[
    room('1', 'A', DateTime.utc(2026, 12, 31, 21, 30)),
    room('2', 'B', DateTime.utc(2027, 1, 10, 9)),
    room('3', 'C', DateTime.utc(2026, 1, 10, 9)),
    room('4', 'D', DateTime.utc(2026, 12, 19, 9)),
  ];

  Future<List<String>> read(DateTime? month) async {
    final reader = ReadPlayerExport(
      player: (id) async => Result.ok('Ali'),
      months: (id) async => Result.ok(<DateTime>[]),
      roomsOf: (id) async => Result.ok(rooms),
      seasons: () async => Result.ok(<CompetitionSeason>[]),
      leagues: _NoLeagues(),
      rounds: _NoRounds(),
      sheets: _NoSheets(),
      moves: _NoMoves(),
      profiles: _NoProfiles(),
      points: _NoPoints(),
      duelSheets: _EmptyRooms(),
    );
    final result = await reader.read(
      user: user,
      h2h: false,
      monthly: false,
      friends: true,
      month: month,
    );
    final ok = result as Ok<(PlayerExportData, bool)>;
    return ok.value.$1.rooms.map((r) => r.room).toList();
  }

  test(
    'January 2027 holds the room made at 00:30 Riyadh on 1 January',
    () async {
      expect(await read(DateTime.utc(2027, 1)), <String>['A', 'B']);
    },
  );

  test(
    'December 2026 does not hold it, and January 2026 is its own month',
    () async {
      expect(await read(DateTime.utc(2026, 12)), <String>['D']);
      expect(await read(DateTime.utc(2026, 1)), <String>['C']);
    },
  );

  test('no month pick keeps every room', () async {
    expect(await read(null), <String>['A', 'B', 'C', 'D']);
  });
}
