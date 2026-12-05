/// `GET /weeks` and `GET /weeks/{week}` from the real entry points: the
/// route handlers, the real use cases and the real mapper over scripted
/// stores. A player reads the crowned weeks with their podium, and a week's
/// board, live; no tie-break figure and no owner reason crosses the wire.
library;

import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/weeks/[week]/index.dart' as week_route;
// NK418c2_06
// ignore: always_use_package_imports
import '../../routes/weeks/[week]/photos/[userId]/index.dart' as photo_route;
// ignore: always_use_package_imports
import '../../routes/weeks/index.dart' as list_route;
import 'competition_route_harness.dart';

// NK418c1_05
const _owner = '00000000-0000-4000-8418-0000000000aa';
const _player = '00000000-0000-4000-8418-0000000000bb';
const _u1 = '00000000-0000-4000-8418-000000000001';
const _u2 = '00000000-0000-4000-8418-000000000002';
const _u3 = '00000000-0000-4000-8418-000000000003';
const _u4 = '00000000-0000-4000-8418-000000000004';
const _p1 = '00000000-0000-4000-8518-000000000001';
const _p2 = '00000000-0000-4000-8518-000000000002';
const _p3 = '00000000-0000-4000-8518-000000000003';
const _p4 = '00000000-0000-4000-8518-000000000004';
const _fWeek = 'c4180000-0000-4000-8000-0000000000f1';
const _fPrior = 'c4180000-0000-4000-8000-0000000000f2';

const _reader = AuthenticatedUser(
  userId: UserId(_player),
  role: PlatformRole.user,
);

/// A week long past: the board of a closed week.
final WeekWindow _week =
    (WeekWindow.tryParse('2026-11-23') as Ok<WeekWindow>).value;

String _nameOf(String id) => 'P${id.substring(35)}';

final class _Champions implements WeekChampionRepository {
  final List<WeekChampion> rows = [];
  bool failing = false;

  /// Stored pictures, keyed `<week>/<user>`.
  // NK418c2_07
  final Map<String, StoredAvatar> photos = {};

  @override
  Future<Result<WeekChampion?>> activeOf(WeekWindow week) async =>
      const Result.ok(null);

  @override
  Future<Result<List<WeekChampion>>> historyOf(WeekWindow week) async =>
      Result.ok(List<WeekChampion>.of(rows));

  @override
  Future<Result<List<WeekChampion>>> list({required int limit}) async => failing
      ? const Result.err(AppError.transient('test.down', 'down'))
      : Result.ok(rows.take(limit).toList());

  @override
  Future<Result<void>> crown({
    required WeekWindow week,
    required WeekChampionToCrown champion,
    required WeekCrownSource source,
    required UserId crownedBy,
    required DateTime crownedAt,
    String? reason,
  }) async => const Result.ok(null);

  @override
  Future<Result<void>> replace({
    required WeekWindow week,
    required WeekChampionToCrown champion,
    required String reason,
    required UserId replacedBy,
    required DateTime replacedAt,
  }) async => const Result.ok(null);

  @override
  Future<Result<bool>> setPhoto({
    required WeekWindow week,
    required UserId user,
    required List<int> bytes,
    required String mime,
    required DateTime now,
  }) async => const Result.ok(true);

  // NK418c2_08
  @override
  Future<Result<StoredAvatar?>> photo({
    required WeekWindow week,
    required UserId user,
  }) async => failing
      ? const Result.err(AppError.transient('test.down', 'down'))
      : Result.ok(photos['${week.key}/${user.value}']);
}

final class _Podium implements WeekPodiumRepository {
  final List<WeekPodiumPlace> places = [];
  bool failing = false;

  @override
  Future<Result<List<WeekPodiumPlace>>> list({required int limit}) async =>
      failing
      ? const Result.err(AppError.transient('test.down', 'down'))
      : Result.ok(places.take(limit).toList());

  @override
  Future<Result<List<WeekPodiumPlace>>> of(WeekWindow week) async =>
      Result.ok(List<WeekPodiumPlace>.of(places));

  @override
  Future<Result<void>> set({
    required WeekWindow week,
    required List<PodiumPlaceToSet> places,
    required UserId setBy,
    required DateTime setAt,
  }) async => const Result.ok(null);

  @override
  Future<Result<void>> replace({
    required WeekWindow week,
    required List<PodiumPlaceToSet> places,
    required UserId replacedBy,
    required DateTime replacedAt,
  }) async => const Result.ok(null);
}

final class _Readers implements WeekFixtureReader, WeekTotalsReader {
  final List<WeekPlayerTotals> weekTotals = [];

  @override
  Future<Result<List<FixtureRef>>> fixturesBetween({
    required DateTime fromAt,
    required DateTime toAt,
  }) async =>
      Result.ok([FixtureRef(fromAt == _week.startAt ? _fWeek : _fPrior)]);

  @override
  Future<Result<List<WeekPlayerTotals>>> totalsByUser(
    List<FixtureRef> fixtures,
  ) async => Result.ok(
    fixtures.single.value == _fWeek ? weekTotals : const <WeekPlayerTotals>[],
  );
}

final class _Participants implements ParticipantReader {
  @override
  Future<Result<Participant?>> findParticipantById(ParticipantId id) async =>
      const Result.ok(null);

  @override
  Future<Result<Map<String, String>>> findDisplayNames(
    List<ParticipantId> ids,
  ) async => Result.ok({for (final id in ids) id.value: _nameOf(id.value)});

  @override
  Future<Result<Map<String, ParticipantAvatarRef>>> findAvatarRefs(
    List<ParticipantId> ids,
  ) async => const Result.ok({});
}

WeekPlayerTotals _totals(
  String user,
  String participant, {
  required int points,
  required int exact,
  required int outcome,
}) =>
    (WeekPlayerTotals.of(
              userId: UserId(user),
              participantId: ParticipantId(participant),
              totalPoints: points,
              fixturesScored: 20,
              exactCount: exact,
              decidedCount: 20,
              outcomeCount: outcome,
              joinedAt: DateTime.utc(2026, 10, 31, 22),
            )
            as Ok<WeekPlayerTotals>)
        .value;

final class _World {
  _World() {
    readers.weekTotals.addAll([
      _totals(_u3, _p3, points: 21, exact: 7, outcome: 9),
      _totals(_u1, _p1, points: 30, exact: 10, outcome: 5),
      _totals(_u4, _p4, points: 18, exact: 6, outcome: 4),
      _totals(_u2, _p2, points: 24, exact: 8, outcome: 6),
    ]);
  }

  final _Champions champions = _Champions();
  final _Podium podium = _Podium();
  final _Readers readers = _Readers();

  late final CompositionRoot root = CompositionRoot.forTesting(
    listWeekChampions: ListWeekChampions(champions: champions),
    listWeekPodium: ListWeekPodium(podium: podium),
    // NK418c2_09
    readWeekChampionPhoto: ReadWeekChampionPhoto(champions: champions),
    getWeekBoard: GetWeekBoard(
      weekFinalBoard: WeekFinalBoard(
        weekFixtureReader: readers,
        weekTotalsReader: readers,
        participantReader: _Participants(),
      ),
    ),
  );

  /// A standing crowning of the owner's seat, for [user] on the week, with
  /// the reason an owner gave and a picture.
  void crowned(String user) => champions.rows.add(
    WeekChampion(
      week: _week,
      userId: UserId(user),
      displayName: _nameOf(user),
      points: 30,
      exactCount: 10,
      decidedCount: 20,
      source: WeekCrownSource.owner,
      reason: 'tie on the lead',
      crownedAt: DateTime.utc(2026, 12, 1, 9),
      crownedBy: const UserId(_owner),
      photoUpdatedAt: DateTime.utc(2026, 12, 1, 10),
    ),
  );

  Future<Response> list({HttpMethod method = HttpMethod.get}) => list_route
      .onRequest(wireContext(root: root, principal: _reader, method: method));

  Future<Response> read(String week, {HttpMethod method = HttpMethod.get}) =>
      week_route.onRequest(
        wireContext(root: root, principal: _reader, method: method),
        week,
      );

  // NK418c2_10
  Future<Response> photo(
    String week,
    String user, {
    HttpMethod method = HttpMethod.get,
  }) => photo_route.onRequest(
    wireContext(root: root, principal: _reader, method: method),
    week,
    user,
  );
}

List<Map<Object?, Object?>> _list(Object? raw) =>
    (raw! as List).cast<Map<Object?, Object?>>();

// NK418c2_11
Future<List<int>> _bytesOf(Response response) => response
    .bytes()
    .fold<List<int>>(<int>[], (acc, chunk) => acc..addAll(chunk));

void main() {
  group('GET /weeks', () {
    test('a crowned week with its podium and a day-long celebration', () async {
      final world = _World()..crowned(_u1);
      world.podium.places.add(
        WeekPodiumPlace(
          week: _week,
          place: 2,
          userId: const UserId(_u2),
          displayName: _nameOf(_u2),
          points: 24,
          exactCount: 8,
          decidedCount: 20,
        ),
      );

      final response = await world.list();

      expect(response.statusCode, HttpStatus.ok);
      final body = await decodeBody(response);
      final champion = _list(body['champions']).single;
      expect(champion['week'], '2026-11-23');
      expect(champion['user_id'], _u1);
      expect(champion['celebrate_until'], '2026-11-30T21:00:00.000Z');
      expect(champion['photo_url'], startsWith('/weeks/2026-11-23/photos/'));
      expect(_list(body['podium']).single['place'], 2);
    });

    test('nothing the owner wrote crosses the wire', () async {
      final world = _World()..crowned(_u1);

      final body = await decodeBody(await world.list());

      final champion = _list(body['champions']).single;
      expect(champion.containsKey('reason'), false);
      expect(champion.containsKey('source'), false);
      expect(champion.containsKey('crowned_by'), false);
    });

    test('no crowned week is an empty list, not an error', () async {
      final response = await _World().list();

      expect(response.statusCode, HttpStatus.ok);
      final body = await decodeBody(response);
      expect(body['champions'], isEmpty);
      expect(body['podium'], isEmpty);
    });

    test(
      'a podium that cannot be read leaves the champions standing',
      () async {
        final world = _World()..crowned(_u1);
        world.podium.failing = true;

        final response = await world.list();

        expect(response.statusCode, HttpStatus.ok);
        final body = await decodeBody(response);
        expect(_list(body['champions']), hasLength(1));
        expect(body['podium'], isEmpty);
      },
    );

    test('champions that cannot be read are a retryable error', () async {
      final world = _World();
      world.champions.failing = true;

      final response = await world.list();

      expect(response.statusCode, HttpStatus.serviceUnavailable);
    });

    test('only GET is answered', () async {
      final response = await _World().list(method: HttpMethod.post);

      expect(response.statusCode, HttpStatus.methodNotAllowed);
    });

    test('a root without the use-case answers unavailable', () async {
      final response = await list_route.onRequest(
        wireContext(
          root: CompositionRoot.forTesting(),
          principal: _reader,
          method: HttpMethod.get,
        ),
      );

      expect(response.statusCode, HttpStatus.serviceUnavailable);
      expect((await decodeBody(response))['code'], 'weeks.unavailable');
    });
  });

  group('GET /weeks/{week}', () {
    test('a closed week ranked, with no tie-break figure', () async {
      final response = await _World().read('2026-11-23');

      expect(response.statusCode, HttpStatus.ok);
      final body = await decodeBody(response);
      expect(body['week'], '2026-11-23');
      expect(body['starts_at'], '2026-11-22T21:00:00.000Z');
      expect(body['ends_at'], '2026-11-29T21:00:00.000Z');
      expect(body['is_over'], true);
      final entries = _list(body['entries']);
      expect(entries.map((e) => e['user_id']), [_u1, _u2, _u3, _u4]);
      expect(entries.map((e) => e['rank']), [1, 2, 3, 4]);
      expect(entries.first['display_name'], 'P1');
      expect(entries.first['points'], 30);
      expect(entries.first.containsKey('prior_points'), false);
    });

    test('current is the week of now, empty when nothing is scored', () async {
      final before = WeekWindow.containing(DateTime.now()).key;

      final response = await _World().read('current');

      final after = WeekWindow.containing(DateTime.now()).key;
      expect(response.statusCode, HttpStatus.ok);
      final body = await decodeBody(response);
      expect([before, after], contains(body['week']));
      expect(body['is_over'], false);
      expect(body['entries'], isEmpty);
    });

    test('a malformed, a non-Monday and a future week are refused', () async {
      final world = _World();
      final future = WeekWindow.containing(
        DateTime.now().add(const Duration(days: 21)),
      ).key;

      final malformed = await world.read('banana');
      final tuesday = await world.read('2026-12-01');
      final ahead = await world.read(future);

      expect(malformed.statusCode, HttpStatus.badRequest);
      expect((await decodeBody(malformed))['code'], 'week.start_malformed');
      expect(tuesday.statusCode, HttpStatus.badRequest);
      expect((await decodeBody(tuesday))['code'], 'week.not_monday');
      expect(ahead.statusCode, HttpStatus.badRequest);
      expect((await decodeBody(ahead))['code'], 'week.not_started');
    });

    test('only GET is answered', () async {
      final response = await _World().read(
        '2026-11-23',
        method: HttpMethod.post,
      );

      expect(response.statusCode, HttpStatus.methodNotAllowed);
    });

    test('a root without the use-case answers unavailable', () async {
      final response = await week_route.onRequest(
        wireContext(
          root: CompositionRoot.forTesting(),
          principal: _reader,
          method: HttpMethod.get,
        ),
        '2026-11-23',
      );

      expect(response.statusCode, HttpStatus.serviceUnavailable);
      expect((await decodeBody(response))['code'], 'weeks.unavailable');
    });
  });

  // NK418c2_12
  group('GET /weeks/{week}/photos/{user}', () {
    const List<int> png = <int>[137, 80, 78, 71];

    StoredAvatar stored() => StoredAvatar(
      bytes: png,
      mime: 'image/png',
      updatedAt: DateTime.utc(2026, 12, 1, 10),
    );

    test('the stored picture, as cached bytes of its own type', () async {
      final world = _World()..crowned(_u1);
      world.champions.photos['2026-11-23/$_u1'] = stored();

      final response = await world.photo('2026-11-23', _u1);

      expect(response.statusCode, HttpStatus.ok);
      expect(response.headers[HttpHeaders.contentTypeHeader], 'image/png');
      expect(
        response.headers[HttpHeaders.cacheControlHeader],
        'private, max-age=31536000, immutable',
      );
      expect(await _bytesOf(response), png);
    });

    test('the URL GET /weeks hands out is the URL that serves', () async {
      final world = _World()..crowned(_u1);
      world.champions.photos['2026-11-23/$_u1'] = stored();

      final body = await decodeBody(await world.list());
      final url = Uri.parse(
        _list(body['champions']).single['photo_url']! as String,
      );
      expect(url.pathSegments, ['weeks', '2026-11-23', 'photos', _u1]);

      final response = await world.photo(
        url.pathSegments[1],
        url.pathSegments[3],
      );

      expect(response.statusCode, HttpStatus.ok);
      expect(await _bytesOf(response), png);
    });

    test('no picture is 404', () async {
      final response = await _World().photo('2026-11-23', _u1);

      expect(response.statusCode, HttpStatus.notFound);
    });

    test('a picture of another user or week is not served', () async {
      final world = _World()..crowned(_u1);
      world.champions.photos['2026-11-23/$_u1'] = stored();

      final otherUser = await world.photo('2026-11-23', _u2);
      final otherWeek = await world.photo('2026-11-16', _u1);

      expect(otherUser.statusCode, HttpStatus.notFound);
      expect(otherWeek.statusCode, HttpStatus.notFound);
    });

    test('a malformed week, a non-Monday and a bad user are 400', () async {
      final world = _World();

      final malformed = await world.photo('banana', _u1);
      final current = await world.photo('current', _u1);
      final tuesday = await world.photo('2026-12-01', _u1);
      final badUser = await world.photo('2026-11-23', 'not-a-uuid');

      expect(malformed.statusCode, HttpStatus.badRequest);
      expect((await decodeBody(malformed))['code'], 'week.start_malformed');
      expect(current.statusCode, HttpStatus.badRequest);
      expect((await decodeBody(current))['code'], 'week.start_malformed');
      expect(tuesday.statusCode, HttpStatus.badRequest);
      expect((await decodeBody(tuesday))['code'], 'week.not_monday');
      expect(badUser.statusCode, HttpStatus.badRequest);
      expect((await decodeBody(badUser))['code'], 'identity.user_id_malformed');
    });

    test('a store that cannot be read is a retryable error', () async {
      final world = _World();
      world.champions.failing = true;

      final response = await world.photo('2026-11-23', _u1);

      expect(response.statusCode, HttpStatus.serviceUnavailable);
    });

    test('only GET is answered', () async {
      final response = await _World().photo(
        '2026-11-23',
        _u1,
        method: HttpMethod.post,
      );

      expect(response.statusCode, HttpStatus.methodNotAllowed);
    });

    test('a root without the use-case answers unavailable', () async {
      final response = await photo_route.onRequest(
        wireContext(
          root: CompositionRoot.forTesting(),
          principal: _reader,
          method: HttpMethod.get,
        ),
        '2026-11-23',
        _u1,
      );

      expect(response.statusCode, HttpStatus.serviceUnavailable);
      expect((await decodeBody(response))['code'], 'weeks.unavailable');
    });
  });
}
