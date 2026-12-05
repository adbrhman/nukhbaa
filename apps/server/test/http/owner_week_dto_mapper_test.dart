import 'package:application/application.dart';
import 'package:contracts/contracts.dart';
import 'package:domain/domain.dart';
import 'package:server/http/avatar_url.dart';
import 'package:server/http/owner_week_dto_mapper.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// NK417b_04
/// Script 417b: the owners' weeks reach the wire as the owner reads them.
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

  final WeekChampion ownerCrowned = WeekChampion(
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
  final WeekChampion serverCrowned = WeekChampion(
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
  final WeekPodiumPlace third = WeekPodiumPlace(
    week: week,
    place: 3,
    userId: sami,
    displayName: 'سامي',
    points: 17,
    exactCount: 2,
    decidedCount: 9,
    photoUpdatedAt: photoAt,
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

  OwnerWeekDetail detailOf({WeekChampion? champion}) => OwnerWeekDetail(
    week: week,
    isOver: true,
    state: WeekCrownState(
      fixtures: 12,
      waiting: 1,
      skipped: 2,
      rescore: 3,
      waitingNames: 'الهلال × النصر',
      skippedNames: 'الأهلي × الاتحاد',
      lastResultAt: DateTime.utc(2026, 11, 29, 20),
    ),
    champion: champion,
    history: champion == null ? <WeekChampion>[] : <WeekChampion>[champion],
    podium: <WeekPodiumPlace>[third],
    board: board().entries,
    leaderCount: 1,
  );

  test('an owner crowning carries its reason and both picture links', () {
    final OwnerWeekChampionDto dto = ownerWeekChampionToDto(ownerCrowned);

    expect(dto.source, 'owner');
    expect(dto.reason, 'تعادل على الصدارة');
    expect(dto.crownedBy, owner.value);
    expect(dto.crownedAt, '2026-12-01T09:00:00.000Z');
    expect(dto.supersededAt, isNull);
    expect(
      dto.photoUrl,
      '/weeks/2026-11-23/photos/${ahmed.value}'
      '?v=${photoAt.millisecondsSinceEpoch}',
    );
    expect(dto.avatarUrl, avatarUrlOf(userId: ahmed, updatedAt: avatarAt));
  });

  test('the server crowning has no reason and no pictures', () {
    final OwnerWeekChampionDto dto = ownerWeekChampionToDto(serverCrowned);

    expect(dto.source, 'auto');
    expect(dto.reason, isNull);
    expect(dto.photoUrl, isNull);
    expect(dto.avatarUrl, isNull);
    expect(dto.toJson().containsKey('reason'), isFalse);
  });

  test('a podium place links its picture under the week', () {
    final OwnerWeekPodiumDto dto = ownerWeekPodiumToDto(third);

    expect(dto.place, 3);
    expect(dto.photoUrl, startsWith('/weeks/2026-11-23/photos/${sami.value}'));
    expect(dto.avatarUrl, isNull);
  });

  test('a week page maps state, board and window, and survives the wire', () {
    final OwnerWeekDetailDto dto = ownerWeekDetailToDto(
      detailOf(champion: ownerCrowned),
    );

    expect(dto.week, '2026-11-23');
    expect(dto.startsAt, '2026-11-22T21:00:00.000Z');
    expect(dto.endsAt, '2026-11-29T21:00:00.000Z');
    expect(dto.isOver, isTrue);
    expect(dto.state.waiting, 1);
    expect(dto.state.skippedNames, 'الأهلي × الاتحاد');
    expect(dto.state.lastResultAt, '2026-11-29T20:00:00.000Z');
    expect(dto.champion!.userId, ahmed.value);
    expect(dto.history.single.userId, ahmed.value);
    expect(dto.board.map((l) => l.rank), [1, 2]);
    expect(dto.board.map((l) => l.userId), [ahmed.value, sami.value]);
    expect(dto.board.first.priorPoints, 40);
    expect(dto.board.first.avatarUrl, isNotNull);
    expect(dto.board.last.avatarUrl, isNull);
    expect(dto.leaderCount, 1);
    expect(OwnerWeekDetailDto.fromJson(dto.toJson()).toJson(), dto.toJson());
  });

  test('a week with no champion maps without one', () {
    final OwnerWeekDetailDto dto = ownerWeekDetailToDto(detailOf());

    expect(dto.champion, isNull);
    expect(dto.history, isEmpty);
    expect(dto.toJson().containsKey('champion'), isFalse);
  });

  test('the list keeps its order and each week its own podium', () {
    final WeekWindow later = ok(WeekWindow.tryParse('2026-11-30'));

    final OwnerWeeksDto dto = ownerWeeksToDto(<OwnerWeekSummary>[
      OwnerWeekSummary(
        week: later,
        isOver: false,
        podium: const <WeekPodiumPlace>[],
      ),
      OwnerWeekSummary(
        week: week,
        isOver: true,
        champion: ownerCrowned,
        podium: <WeekPodiumPlace>[third],
      ),
    ]);

    expect(dto.weeks.map((w) => w.week), ['2026-11-30', '2026-11-23']);
    expect(dto.weeks.first.isOver, isFalse);
    expect(dto.weeks.first.champion, isNull);
    expect(dto.weeks.first.podium, isEmpty);
    expect(dto.weeks.last.champion!.displayName, 'أحمد');
    expect(dto.weeks.last.podium.single.place, 3);
    expect(dto.weeks.last.endsAt, '2026-11-29T21:00:00.000Z');
  });
}
