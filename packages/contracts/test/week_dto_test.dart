import 'package:contracts/contracts.dart';
import 'package:test/test.dart';

// NK418b_02
/// Script 418b: the weekly contest as the players read it survives the wire.
void main() {
  const WeekChampionDto champion = WeekChampionDto(
    week: '2026-11-23',
    userId: 'u-1',
    displayName: 'Ahmad',
    points: 21,
    exactCount: 3,
    decidedCount: 9,
    crownedAt: '2026-11-30T21:00:00.000Z',
    celebrateUntil: '2026-11-30T21:00:00.000Z',
    photoUrl: '/weeks/2026-11-23/photos/u-1?v=5',
    avatarUrl: '/users/u-1/avatar?v=3',
  );
  const WeekPodiumDto third = WeekPodiumDto(
    week: '2026-11-23',
    place: 3,
    userId: 'u-3',
    displayName: 'Omar',
    points: 17,
    exactCount: 2,
    decidedCount: 9,
  );
  const WeekPodiumDto second = WeekPodiumDto(
    week: '2026-11-23',
    place: 2,
    userId: 'u-2',
    displayName: 'Sara',
    points: 20,
    exactCount: 2,
    decidedCount: 9,
  );
  const WeekPodiumDto other = WeekPodiumDto(
    week: '2026-11-16',
    place: 2,
    userId: 'u-4',
    displayName: 'Lina',
    points: 15,
    exactCount: 1,
    decidedCount: 8,
  );

  test('the champions and their podium round-trip through JSON', () {
    const WeekChampionsDto list = WeekChampionsDto(
      champions: [champion],
      podium: [third, second, other],
    );

    final WeekChampionsDto back = WeekChampionsDto.fromJson(list.toJson());

    expect(back.schemaVersion, WeekChampionsDto.currentSchemaVersion);
    expect(back.champions.single.userId, 'u-1');
    expect(back.champions.single.photoUrl, '/weeks/2026-11-23/photos/u-1?v=5');
    expect(back.champions.single.avatarUrl, '/users/u-1/avatar?v=3');
    expect(back.podium, hasLength(3));
  });

  test('the podium of a week comes second place first, and only its own', () {
    const WeekChampionsDto list = WeekChampionsDto(
      champions: [champion],
      podium: [third, other, second],
    );

    final places = list.podiumOf('2026-11-23');

    expect(places.map((p) => p.place), [2, 3]);
    expect(places.map((p) => p.userId), ['u-2', 'u-3']);
  });

  test('a picture link that is not there is not on the wire', () {
    final Map<String, Object?> json = second.toJson();

    expect(json.containsKey('photo_url'), isFalse);
    expect(json.containsKey('avatar_url'), isFalse);
  });

  test('accuracy is the exact scorelines over the decided ones', () {
    expect(champion.accuracyPercent, 33);
    expect(
      const WeekChampionDto(
        week: '2026-11-23',
        userId: 'u-9',
        displayName: 'New',
        points: 0,
        exactCount: 0,
        decidedCount: 0,
        crownedAt: '',
        celebrateUntil: '',
      ).accuracyPercent,
      isNull,
    );
  });

  test('a body with keys missing still reads, empty', () {
    final WeekChampionsDto empty = WeekChampionsDto.fromJson(
      const <String, Object?>{},
    );
    final WeekBoardDto board = WeekBoardDto.fromJson(const <String, Object?>{});

    expect(empty.champions, isEmpty);
    expect(empty.podium, isEmpty);
    expect(board.entries, isEmpty);
    expect(board.isOver, isFalse);
  });

  test('the board round-trips and carries no tie-break figure', () {
    const WeekBoardDto board = WeekBoardDto(
      week: '2026-11-23',
      startsAt: '2026-11-22T21:00:00.000Z',
      endsAt: '2026-11-29T21:00:00.000Z',
      isOver: false,
      entries: [
        WeekBoardEntryDto(
          rank: 1,
          userId: 'u-1',
          displayName: 'Ahmad',
          points: 21,
          exactCount: 3,
          outcomeCount: 4,
          decidedCount: 9,
          fixturesScored: 9,
          avatarUrl: '/users/u-1/avatar?v=3',
        ),
      ],
    );

    final Map<String, Object?> json = board.toJson();
    final WeekBoardDto back = WeekBoardDto.fromJson(json);

    expect(back.week, '2026-11-23');
    expect(back.isOver, isFalse);
    expect(back.entries.single.rank, 1);
    expect(back.entries.single.outcomeCount, 4);
    expect(back.entries.single.fixturesScored, 9);
    expect(back.entries.single.avatarUrl, '/users/u-1/avatar?v=3');
    final Map<String, Object?> line =
        (json['entries']! as List<Object?>).single! as Map<String, Object?>;
    expect(line.containsKey('prior_points'), isFalse);
  });
}
