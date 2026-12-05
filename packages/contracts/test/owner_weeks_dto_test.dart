import 'package:contracts/contracts.dart';
import 'package:test/test.dart';

// NK417b_03
/// Script 417b: the owners' page of the weekly contest survives the wire.
void main() {
  const OwnerWeekChampionDto champion = OwnerWeekChampionDto(
    userId: 'u-1',
    displayName: 'أحمد',
    points: 21,
    exactCount: 4,
    decidedCount: 9,
    source: 'owner',
    crownedAt: '2026-12-01T09:00:00.000Z',
    crownedBy: 'owner-1',
    reason: 'تعادل على الصدارة',
    photoUrl: '/weeks/2026-11-23/photos/u-1?v=5',
    avatarUrl: '/users/u-1/avatar?v=3',
  );
  const OwnerWeekPodiumDto second = OwnerWeekPodiumDto(
    place: 2,
    userId: 'u-2',
    displayName: 'سامي',
    points: 19,
    exactCount: 3,
    decidedCount: 9,
  );
  const OwnerWeekDetailDto detail = OwnerWeekDetailDto(
    week: '2026-11-23',
    startsAt: '2026-11-22T21:00:00.000Z',
    endsAt: '2026-11-29T21:00:00.000Z',
    isOver: true,
    state: OwnerWeekStateDto(
      fixtures: 12,
      waiting: 1,
      skipped: 2,
      rescore: 3,
      waitingNames: 'الهلال × النصر',
      skippedNames: 'الأهلي × الاتحاد',
      lastResultAt: '2026-11-29T20:00:00.000Z',
    ),
    champion: champion,
    history: <OwnerWeekChampionDto>[champion],
    podium: <OwnerWeekPodiumDto>[second],
    board: <OwnerWeekBoardLineDto>[
      OwnerWeekBoardLineDto(
        rank: 1,
        userId: 'u-1',
        displayName: 'أحمد',
        points: 21,
        exactCount: 4,
        outcomeCount: 3,
        decidedCount: 9,
        fixturesScored: 12,
        priorPoints: 40,
        avatarUrl: '/users/u-1/avatar?v=3',
      ),
    ],
    leaderCount: 1,
  );

  test('a week page survives JSON, picture links and reason kept', () {
    final Map<String, Object?> json = detail.toJson();

    final OwnerWeekDetailDto back = OwnerWeekDetailDto.fromJson(json);

    expect(back.toJson(), json);
    expect(back.week, '2026-11-23');
    expect(back.champion!.photoUrl, '/weeks/2026-11-23/photos/u-1?v=5');
    expect(back.champion!.reason, 'تعادل على الصدارة');
    expect(back.podium.single.place, 2);
    expect(back.state.waitingNames, 'الهلال × النصر');
    expect(back.leaderCount, 1);
  });

  test('a week without a champion carries no champion key', () {
    const OwnerWeekDetailDto open = OwnerWeekDetailDto(
      week: '2026-11-30',
      startsAt: '2026-11-29T21:00:00.000Z',
      endsAt: '2026-12-06T21:00:00.000Z',
      isOver: false,
      state: OwnerWeekStateDto(fixtures: 0, waiting: 0, skipped: 0, rescore: 0),
      history: <OwnerWeekChampionDto>[],
      podium: <OwnerWeekPodiumDto>[],
      board: <OwnerWeekBoardLineDto>[],
      leaderCount: 0,
    );

    final Map<String, Object?> json = open.toJson();

    expect(json.containsKey('champion'), isFalse);
    expect(json.containsKey('replaced'), isFalse);
    expect(OwnerWeekDetailDto.fromJson(json).champion, isNull);
  });

  test('the list keeps the order of its weeks', () {
    const OwnerWeeksDto list = OwnerWeeksDto(
      weeks: <OwnerWeekSummaryDto>[
        OwnerWeekSummaryDto(
          week: '2026-11-30',
          startsAt: '2026-11-29T21:00:00.000Z',
          endsAt: '2026-12-06T21:00:00.000Z',
          isOver: false,
          podium: <OwnerWeekPodiumDto>[],
        ),
        OwnerWeekSummaryDto(
          week: '2026-11-23',
          startsAt: '2026-11-22T21:00:00.000Z',
          endsAt: '2026-11-29T21:00:00.000Z',
          isOver: true,
          champion: champion,
          podium: <OwnerWeekPodiumDto>[second],
        ),
      ],
    );

    final OwnerWeeksDto back = OwnerWeeksDto.fromJson(list.toJson());

    expect(back.weeks.map((w) => w.week), ['2026-11-30', '2026-11-23']);
    expect(back.weeks.first.champion, isNull);
    expect(back.weeks.last.champion!.userId, 'u-1');
    expect(back.schemaVersion, OwnerWeeksDto.currentSchemaVersion);
  });

  test('missing keys read as empty, never throw', () {
    final OwnerWeekDetailDto empty = OwnerWeekDetailDto.fromJson(
      const <String, Object?>{},
    );

    expect(empty.week, '');
    expect(empty.isOver, isFalse);
    expect(empty.state.fixtures, 0);
    expect(empty.board, isEmpty);
    expect(OwnerWeeksDto.fromJson(const <String, Object?>{}).weeks, isEmpty);
  });

  test('the crowning body reads the player and the reason as sent', () {
    const OwnerWeekCrownDto body = OwnerWeekCrownDto(
      userId: 'u-1',
      reason: 'سبب',
    );

    final Map<String, Object?> json = body.toJson();

    expect(OwnerWeekCrownDto.userIdOf(json), 'u-1');
    expect(OwnerWeekCrownDto.reasonOf(json), 'سبب');
    expect(OwnerWeekCrownDto.userIdOf(const {'user_id': 7}), isNull);
    expect(OwnerWeekCrownDto.reasonOf(const {'reason': 7}), isNull);
    expect(OwnerWeekCrownDto.reasonOf(const <String, Object?>{}), isNull);
  });
}
