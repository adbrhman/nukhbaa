import 'dart:typed_data';

import 'package:api_client/api_client.dart';
import 'package:contracts/contracts.dart';
import 'package:http/http.dart' as http;
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'support/mock_transport.dart';

// NK418d_02
/// Script 418d: the weekly contest as a player reads it, through
/// `LeaderboardsApi` over a real `ApiTransport`: the champions with their
/// podium (`GET /weeks`), a week's board (`GET /weeks/{week}`) and the
/// celebration picture from the URL the server built.
const Map<String, Object?> _champion = {
  'week': '2026-11-23',
  'user_id': 'u-1',
  'display_name': 'Ahmad',
  'points': 30,
  'exact_count': 10,
  'decided_count': 20,
  'crowned_at': '2026-11-30T21:05:00.000Z',
  'celebrate_until': '2026-11-30T21:00:00.000Z',
  'photo_url': '/weeks/2026-11-23/photos/u-1?v=1764583200000',
};

const Map<String, Object?> _second = {
  'week': '2026-11-23',
  'place': 2,
  'user_id': 'u-2',
  'display_name': 'Sara',
  'points': 24,
  'exact_count': 8,
  'decided_count': 20,
};

const Map<String, Object?> _board = {
  'schema_version': 1,
  'week': '2026-11-23',
  'starts_at': '2026-11-22T21:00:00.000Z',
  'ends_at': '2026-11-29T21:00:00.000Z',
  'is_over': true,
  'entries': [
    {
      'rank': 1,
      'user_id': 'u-1',
      'display_name': 'Ahmad',
      'points': 30,
      'exact_count': 10,
      'outcome_count': 5,
      'decided_count': 20,
      'fixtures_scored': 20,
    },
    {
      'rank': 2,
      'user_id': 'u-2',
      'display_name': 'Sara',
      'points': 24,
      'exact_count': 8,
      'outcome_count': 6,
      'decided_count': 20,
      'fixtures_scored': 20,
    },
  ],
};

void main() {
  test('GET /weeks reads the champions and their podium', () async {
    final ctx = buildTransport(
      (_) async => okJson(const {
        'schema_version': 1,
        'champions': [_champion],
        'podium': [_second],
      }),
    );

    final result = await LeaderboardsApi(ctx.transport).weekChampions();

    final list = (result as Ok<WeekChampionsDto>).value;
    expect(list.champions.single.displayName, 'Ahmad');
    expect(list.champions.single.week, '2026-11-23');
    expect(list.podiumOf('2026-11-23').single.displayName, 'Sara');
    expect(ctx.captured.single.method, 'GET');
    expect(ctx.captured.single.url.path, '/weeks');
  });

  test('GET /weeks/{week} reads a week board, ranked', () async {
    final ctx = buildTransport((_) async => okJson(_board));

    final result = await LeaderboardsApi(ctx.transport).weekBoard('2026-11-23');

    final board = (result as Ok<WeekBoardDto>).value;
    expect(board.isOver, true);
    expect(board.entries.map((e) => e.userId), ['u-1', 'u-2']);
    expect(board.entries.first.rank, 1);
    expect(ctx.captured.single.url.path, '/weeks/2026-11-23');
  });

  test('the week of now is asked for by its name, current', () async {
    final ctx = buildTransport((_) async => okJson(_board));

    await LeaderboardsApi(ctx.transport).weekBoard(LeaderboardsApi.currentWeek);

    expect(ctx.captured.single.url.path, '/weeks/current');
  });

  test('a week the server refuses surfaces its code', () async {
    final ctx = buildTransport(
      (_) async => errorEnvelope(400, 'week.not_monday', 'Not a Monday'),
    );

    final result = await LeaderboardsApi(ctx.transport).weekBoard('2026-12-01');

    expect((result as Err<WeekBoardDto>).error.code, 'week.not_monday');
  });

  test('the picture is fetched from the URL GET /weeks handed out', () async {
    final ctx = buildTransport(
      (request) async => request.url.path == '/weeks'
          ? okJson(const {
              'schema_version': 1,
              'champions': [_champion],
            })
          : http.Response.bytes(const [137, 80, 78, 71], 200),
    );
    final api = LeaderboardsApi(ctx.transport);

    final listed = (await api.weekChampions() as Ok<WeekChampionsDto>).value;
    final photo = await api.championPhotoBytes(
      listed.champions.single.photoUrl!,
    );

    expect((photo as Ok<Uint8List?>).value, [137, 80, 78, 71]);
    expect(ctx.captured.last.url.path, '/weeks/2026-11-23/photos/u-1');
    expect(ctx.captured.last.url.queryParameters['v'], '1764583200000');
  });

  test('no picture is Ok(null), not an error', () async {
    final ctx = buildTransport((_) async => bareStatus(404));

    final result = await LeaderboardsApi(
      ctx.transport,
    ).championPhotoBytes('/weeks/2026-11-23/photos/u-1?v=1');

    expect((result as Ok<Uint8List?>).value, isNull);
  });
}
