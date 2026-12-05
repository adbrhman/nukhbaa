import 'package:application/application.dart';
import 'package:contracts/contracts.dart';
import 'package:domain/domain.dart';
import 'package:server/http/avatar_url.dart';
import 'package:server/http/week_dto_mapper.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// NK418b_04
/// Script 418b: the weekly contest reaches the players as they may read it.
void main() {
  const UserId owner = UserId('00000000-0000-4000-8000-000000000001');
  const UserId ahmed = UserId('11111111-1111-4111-8111-111111111111');
  const UserId sami = UserId('22222222-2222-4222-8222-222222222222');
  const ParticipantId ahmedSeat = ParticipantId(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  );
  const ParticipantId samiSeat = ParticipantId(
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  );

  T ok<T extends Object>(Result<T> result) => (result as Ok<T>).value;

  final WeekWindow week = ok(WeekWindow.tryParse('2026-11-23'));
  final DateTime photoAt = DateTime.utc(2026, 12, 1, 10);
  final DateTime avatarAt = DateTime.utc(2026, 11, 1, 8);

  final WeekChampion withPictures = WeekChampion(
    week: week,
    userId: ahmed,
    displayName: 'أحمد',
    points: 21,
    exactCount: 4,
    decidedCount: 9,
    source: WeekCrownSource.owner,
    reason: 'تعادل على الصدارة',
    crownedAt: DateTime.utc(2026, 12, 1, 9),
    crownedBy: owner,
    photoUpdatedAt: photoAt,
    avatarUpdatedAt: avatarAt,
  );
  final WeekChampion bare = WeekChampion(
    week: week,
    userId: sami,
    displayName: 'سامي',
    points: 19,
    exactCount: 3,
    decidedCount: 9,
    source: WeekCrownSource.auto,
    crownedAt: DateTime.utc(2026, 11, 30, 21),
    crownedBy: owner,
  );
  final WeekPodiumPlace second = WeekPodiumPlace(
    week: week,
    place: 2,
    userId: sami,
    displayName: 'سامي',
    points: 17,
    exactCount: 2,
    decidedCount: 9,
    photoUpdatedAt: photoAt,
    avatarUpdatedAt: avatarAt,
  );

  WeekBoard board() => ok(
    WeekBoard.rank(
      window: week,
      totals: <WeekPlayerTotals>[
        ok(
          WeekPlayerTotals.of(
            userId: sami,
            participantId: samiSeat,
            totalPoints: 19,
            fixturesScored: 12,
            exactCount: 3,
            decidedCount: 9,
            outcomeCount: 4,
          ),
        ),
        ok(
          WeekPlayerTotals.of(
            userId: ahmed,
            participantId: ahmedSeat,
            totalPoints: 21,
            fixturesScored: 12,
            exactCount: 4,
            decidedCount: 9,
            outcomeCount: 3,
          ),
        ),
      ],
      displayNames: <String, String>{
        ahmedSeat.value: 'أحمد',
        samiSeat.value: 'سامي',
      },
      priorPoints: <String, int>{ahmed.value: 40},
      avatarUserIds: <String, UserId>{ahmedSeat.value: ahmed},
      avatarUpdatedAt: <String, DateTime>{ahmedSeat.value: avatarAt},
    ),
  );

  test('a champion carries both picture links and a day-long celebration', () {
    final WeekChampionDto dto = weekChampionToDto(withPictures);

    expect(dto.week, '2026-11-23');
    expect(dto.userId, ahmed.value);
    expect(dto.points, 21);
    expect(dto.crownedAt, '2026-12-01T09:00:00.000Z');
    expect(dto.celebrateUntil, '2026-11-30T21:00:00.000Z');
    expect(
      dto.photoUrl,
      '/weeks/2026-11-23/photos/${ahmed.value}'
      '?v=${photoAt.millisecondsSinceEpoch}',
    );
    expect(dto.avatarUrl, avatarUrlOf(userId: ahmed, updatedAt: avatarAt));
  });

  test('a champion never carries the owner reason or the crowning source', () {
    final Map<String, Object?> json = weekChampionToDto(withPictures).toJson();

    expect(json.containsKey('reason'), isFalse);
    expect(json.containsKey('source'), isFalse);
    expect(json.containsKey('crowned_by'), isFalse);
    expect(json.containsKey('superseded_at'), isFalse);
  });

  test('a champion without pictures has no link on the wire', () {
    final WeekChampionDto dto = weekChampionToDto(bare);
    final Map<String, Object?> json = dto.toJson();

    expect(dto.photoUrl, isNull);
    expect(dto.avatarUrl, isNull);
    expect(json.containsKey('photo_url'), isFalse);
    expect(json.containsKey('avatar_url'), isFalse);
  });

  test('a podium place keeps its place and the week picture link', () {
    final WeekPodiumDto dto = weekPodiumToDto(second);

    expect(dto.week, '2026-11-23');
    expect(dto.place, 2);
    expect(dto.userId, sami.value);
    expect(dto.exactCount, 2);
    expect(
      dto.photoUrl,
      '/weeks/2026-11-23/photos/${sami.value}'
      '?v=${photoAt.millisecondsSinceEpoch}',
    );
    expect(dto.avatarUrl, avatarUrlOf(userId: sami, updatedAt: avatarAt));
  });

  test('the champions list keeps its order and its podium', () {
    final WeekChampionsDto dto = weekChampionsToDto(
      <WeekChampion>[withPictures, bare],
      podium: <WeekPodiumPlace>[second],
    );

    expect(dto.champions.map((c) => c.userId), [ahmed.value, sami.value]);
    expect(dto.podiumOf('2026-11-23').single.userId, sami.value);
    expect(weekChampionsToDto(const <WeekChampion>[]).champions, isEmpty);
  });

  test('a week board reads open before the week closes and over after', () {
    final WeekBoardDto open = weekBoardToDto(
      board(),
      now: DateTime.utc(2026, 11, 29, 20, 59),
    );
    final WeekBoardDto over = weekBoardToDto(
      board(),
      now: DateTime.utc(2026, 11, 29, 21),
    );

    expect(open.week, '2026-11-23');
    expect(open.startsAt, '2026-11-22T21:00:00.000Z');
    expect(open.endsAt, '2026-11-29T21:00:00.000Z');
    expect(open.isOver, isFalse);
    expect(over.isOver, isTrue);
  });

  test('a board line has its place, its figures and no tie-break figure', () {
    final WeekBoardDto dto = weekBoardToDto(
      board(),
      now: DateTime.utc(2026, 11, 28),
    );

    expect(dto.entries.map((e) => e.rank), [1, 2]);
    expect(dto.entries.map((e) => e.userId), [ahmed.value, sami.value]);
    expect(dto.entries.first.points, 21);
    expect(dto.entries.first.outcomeCount, 3);
    expect(dto.entries.first.fixturesScored, 12);
    expect(
      dto.entries.first.avatarUrl,
      avatarUrlOf(userId: ahmed, updatedAt: avatarAt),
    );
    expect(dto.entries.last.avatarUrl, isNull);
    final Map<String, Object?> line =
        (dto.toJson()['entries']! as List<Object?>).first!
            as Map<String, Object?>;
    expect(line.containsKey('prior_points'), isFalse);
  });
}
