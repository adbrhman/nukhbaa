import 'package:api_client/api_client.dart';
import 'package:contracts/contracts.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'support/mock_transport.dart';

const _board = <String, Object?>{
  'schema_version': 1,
  'week': '2026-11-23',
  'starts_at': '2026-11-22T21:00:00.000Z',
  'ends_at': '2026-11-29T21:00:00.000Z',
  'is_over': false,
  'entries': [
    {
      'rank': 1,
      'user_id': 'u-2',
      'display_name': 'Friend',
      'points': 9,
      'exact_count': 2,
      'outcome_count': 1,
      'decided_count': 4,
      'fixtures_scored': 4,
    },
  ],
};

void main() {
  test('GET /groups/{id}/week-board/{week} reads the board', () async {
    final ctx = buildTransport((_) async => okJson(_board), token: 'jwt-abc');

    final result = await GroupsApi(
      ctx.transport,
    ).weekBoard('g-1', '2026-11-23');

    final WeekBoardDto board = (result as Ok<WeekBoardDto>).value;
    expect(board.week, '2026-11-23');
    expect(board.entries.single.displayName, 'Friend');
    expect(board.entries.single.points, 9);
    final req = ctx.captured.single;
    expect(req.method, 'GET');
    expect(req.url.path, '/groups/g-1/week-board/2026-11-23');
  });

  test('the week of now is asked for as current', () async {
    final ctx = buildTransport((_) async => okJson(_board), token: 'jwt-abc');

    await GroupsApi(
      ctx.transport,
    ).weekBoard('g-1', LeaderboardsApi.currentWeek);

    expect(ctx.captured.single.url.path, '/groups/g-1/week-board/current');
  });

  test('a refusal reaches the caller with its code', () async {
    final ctx = buildTransport(
      (_) async => errorEnvelope(400, 'week.not_monday', 'no'),
      token: 'jwt-abc',
    );

    final result = await GroupsApi(
      ctx.transport,
    ).weekBoard('g-1', '2026-11-24');

    expect((result as Err<WeekBoardDto>).error.code, 'week.not_monday');
  });
}
