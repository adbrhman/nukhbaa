import 'package:api_client/api_client.dart';
import 'package:contracts/contracts.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'support/mock_transport.dart';

/// The Riyadh day of 13 December 2026.
final DateTime _from = DateTime.utc(2026, 12, 12, 21);
final DateTime _to = DateTime.utc(2026, 12, 13, 21);

const Map<String, String> _day = {
  'from': '2026-12-12T21:00:00.000Z',
  'to': '2026-12-13T21:00:00.000Z',
};

Map<String, Object?> _board() => const FixtureLeaderboardDto(
  seasonId: 's-1',
  entries: <FixtureLeaderboardEntryDto>[],
).toJson();

void main() {
  test('the group day board sends its window as UTC instants', () async {
    final ctx = buildTransport((_) async => okJson(_board()), token: 'jwt');

    final result = await GroupsApi(ctx.transport).monthBoard(
      'g-1',
      's-1',
      // A local time is sent as the same instant.
      fromUtc: _from.toLocal(),
      toUtc: _to,
    );

    expect((result as Ok<FixtureLeaderboardDto>).value.seasonId, 's-1');
    final req = ctx.captured.single;
    expect(req.url.path, '/groups/g-1/seasons/s-1/month-board');
    expect(req.url.queryParameters, _day);
  });

  test('without a window the month board is asked for as before', () async {
    final ctx = buildTransport((_) async => okJson(_board()), token: 'jwt');

    await GroupsApi(ctx.transport).monthBoard('g-1', 's-1');

    expect(ctx.captured.single.url.queryParameters, isEmpty);
  });

  test('the season day board sends the same query', () async {
    final ctx = buildTransport((_) async => okJson(_board()), token: 'jwt');

    await LeaderboardsApi(
      ctx.transport,
    ).fixtureLeaderboard('s-1', fromUtc: _from, toUtc: _to);

    expect(ctx.captured.single.url.queryParameters, _day);
  });

  test('a refused window reaches the caller with its code', () async {
    final ctx = buildTransport(
      (_) async => errorEnvelope(400, 'leaderboard.invalid_window', 'no'),
      token: 'jwt',
    );

    final result = await GroupsApi(
      ctx.transport,
    ).monthBoard('g-1', 's-1', fromUtc: _from);

    expect(
      (result as Err<FixtureLeaderboardDto>).error.code,
      'leaderboard.invalid_window',
    );
  });
}
