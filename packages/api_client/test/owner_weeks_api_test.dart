import 'dart:convert';

import 'package:api_client/api_client.dart';
import 'package:contracts/contracts.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'support/mock_transport.dart';

// NK417d_02
/// Script 417d: the owners' weekly contest, read and crowned through
/// `/owner/weeks` by `AdminApi` over a real `ApiTransport`.
void main() {
  const champion = OwnerWeekChampionDto(
    userId: 'u-1',
    displayName: 'Ahmad',
    points: 21,
    exactCount: 3,
    decidedCount: 9,
    source: 'owner',
    crownedAt: '2026-12-08T09:00:00.000Z',
    crownedBy: 'Owner One',
    reason: 'level on every tie-break',
    photoUrl: '/weeks/2026-11-30/photos/u-1?v=1',
  );
  const podium = OwnerWeekPodiumDto(
    place: 2,
    userId: 'u-2',
    displayName: 'Sara',
    points: 20,
    exactCount: 2,
    decidedCount: 9,
  );
  const board = OwnerWeekBoardLineDto(
    rank: 1,
    userId: 'u-1',
    displayName: 'Ahmad',
    points: 21,
    exactCount: 3,
    outcomeCount: 4,
    decidedCount: 9,
    fixturesScored: 9,
    priorPoints: 55,
  );
  const state = OwnerWeekStateDto(
    fixtures: 9,
    waiting: 0,
    skipped: 1,
    rescore: 0,
    skippedNames: 'Team A x Team B',
  );
  const detail = OwnerWeekDetailDto(
    week: '2026-11-30',
    startsAt: '2026-11-29T21:00:00.000Z',
    endsAt: '2026-12-06T21:00:00.000Z',
    isOver: true,
    state: state,
    champion: champion,
    history: [champion],
    podium: [podium],
    board: [board],
    leaderCount: 2,
  );
  const summary = OwnerWeekSummaryDto(
    week: '2026-11-30',
    startsAt: '2026-11-29T21:00:00.000Z',
    endsAt: '2026-12-06T21:00:00.000Z',
    isOver: true,
    champion: champion,
    podium: [podium],
  );

  test('ownerWeeks reads the list, the current week first', () async {
    final ctx = buildTransport(
      (request) async => okJson(const OwnerWeeksDto(weeks: [summary]).toJson()),
    );

    final result = await AdminApi(ctx.transport).ownerWeeks();

    final list = (result as Ok<OwnerWeeksDto>).value;
    expect(list.weeks, hasLength(1));
    expect(list.weeks.single.week, '2026-11-30');
    expect(list.weeks.single.isOver, isTrue);
    expect(list.weeks.single.champion?.userId, 'u-1');
    expect(list.weeks.single.podium.single.place, 2);
    final sent = ctx.captured.single;
    expect(sent.method, 'GET');
    expect(sent.url.path, '/owner/weeks');
  });

  test('ownerWeek reads one week with its state and board', () async {
    final ctx = buildTransport((request) async => okJson(detail.toJson()));

    final result = await AdminApi(ctx.transport).ownerWeek('2026-11-30');

    final page = (result as Ok<OwnerWeekDetailDto>).value;
    expect(page.week, '2026-11-30');
    expect(page.state.fixtures, 9);
    expect(page.state.skippedNames, 'Team A x Team B');
    expect(page.champion?.reason, 'level on every tie-break');
    expect(page.history, hasLength(1));
    expect(page.board.single.priorPoints, 55);
    expect(page.leaderCount, 2);
    final sent = ctx.captured.single;
    expect(sent.method, 'GET');
    expect(sent.url.path, '/owner/weeks/2026-11-30');
  });

  test('crownOwnerWeek sends the player and the reason', () async {
    final ctx = buildTransport((request) async => okJson(detail.toJson()));

    final result = await AdminApi(ctx.transport).crownOwnerWeek(
      week: '2026-11-30',
      userId: 'u-1',
      reason: 'level on every tie-break',
    );

    final page = (result as Ok<OwnerWeekDetailDto>).value;
    expect(page.champion?.userId, 'u-1');
    final sent = ctx.captured.single;
    expect(sent.method, 'POST');
    expect(sent.url.path, '/owner/weeks/2026-11-30/crown');
    expect(jsonDecode(sent.body), {
      'user_id': 'u-1',
      'reason': 'level on every tie-break',
    });
  });

  test('the picture goes up as bytes with its type', () async {
    final ctx = buildTransport((request) async => okJson(detail.toJson()));

    final result = await AdminApi(ctx.transport).setOwnerWeekPhoto(
      week: '2026-11-30',
      userId: 'u-1',
      bytes: const [137, 80, 78, 71],
      contentType: 'image/png',
    );

    expect(result, isA<Ok<OwnerWeekDetailDto>>());
    final sent = ctx.captured.single;
    expect(sent.method, 'POST');
    expect(sent.url.path, '/owner/weeks/2026-11-30/photos/u-1');
    expect(sent.headers['content-type'], startsWith('image/png'));
    expect(sent.request.bodyBytes, [137, 80, 78, 71]);
  });

  test('a crowned week is refused with its code, like the month', () async {
    final ctx = buildTransport(
      (request) async => errorEnvelope(
        409,
        'week.already_crowned',
        'The week is already crowned',
      ),
    );

    final result = await AdminApi(ctx.transport).crownOwnerWeek(
      week: '2026-11-30',
      userId: 'u-2',
      reason: 'second thoughts',
    );

    final error = (result as Err<OwnerWeekDetailDto>).error;
    expect(error.code, 'week.already_crowned');
  });

  test('an account with no owner seat gets an error, not a list', () async {
    final ctx = buildTransport(
      (request) async =>
          errorEnvelope(404, 'route.not_found', 'Route not found'),
    );

    final result = await AdminApi(ctx.transport).ownerWeeks();

    final error = (result as Err<OwnerWeeksDto>).error;
    expect(error.kind, ErrorKind.invariant);
  });
}
