/// `/owner/weeks/*` from the real entry points: the route handlers, the real
/// `OwnerWeeks` use-case and the real mapper over scripted stores. The owner
/// reads the weeks, reads one, crowns one that is over with a reason, and
/// sets a celebration picture. (The owner gate itself is tested with the
/// other `/owner` routes.)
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
import '../../routes/owner/weeks/[week]/crown/index.dart' as crown_route;
// ignore: always_use_package_imports
import '../../routes/owner/weeks/[week]/index.dart' as week_route;
// ignore: always_use_package_imports
import '../../routes/owner/weeks/[week]/photos/[userId]/index.dart'
    as photo_route;
// ignore: always_use_package_imports
import '../../routes/owner/weeks/index.dart' as list_route;
import 'competition_route_harness.dart';

// NK417c_05
const _owner = '00000000-0000-4000-8417-0000000000aa';
const _admin = '00000000-0000-4000-8417-0000000000bb';
const _u1 = '00000000-0000-4000-8417-000000000001';
const _u2 = '00000000-0000-4000-8417-000000000002';
const _u3 = '00000000-0000-4000-8417-000000000003';
const _u4 = '00000000-0000-4000-8417-000000000004';
const _p1 = '00000000-0000-4000-8517-000000000001';
const _p2 = '00000000-0000-4000-8517-000000000002';
const _p3 = '00000000-0000-4000-8517-000000000003';
const _p4 = '00000000-0000-4000-8517-000000000004';
const _fWeek = 'c4170000-0000-4000-8000-0000000000f1';
const _fPrior = 'c4170000-0000-4000-8000-0000000000f2';

const _ownerSeat = AuthenticatedUser(
  userId: UserId(_owner),
  role: PlatformRole.admin,
);
const _otherAdmin = AuthenticatedUser(
  userId: UserId(_admin),
  role: PlatformRole.admin,
);

/// The week of Monday 30 November 2026 (Riyadh).
final WeekWindow _week =
    (WeekWindow.tryParse('2026-11-30') as Ok<WeekWindow>).value;

/// One hour after the week's end: its last match is over, and the week of
/// Monday 7 December has just opened.
final DateTime _later = _week.endAt.add(const Duration(hours: 1));

String _nameOf(String id) => 'P${id.substring(35)}';

/// What the world did, in order.
final List<String> _log = [];

final class _Champions implements WeekChampionRepository {
  final List<WeekChampion> rows = [];
  bool photoStored = true;
  int photoBytes = 0;
  String? photoMime;

  WeekChampion? get _active => rows.where((row) => row.isActive).firstOrNull;

  @override
  Future<Result<WeekChampion?>> activeOf(WeekWindow week) async =>
      Result.ok(_active);

  @override
  Future<Result<List<WeekChampion>>> historyOf(WeekWindow week) async =>
      Result.ok(List<WeekChampion>.of(rows));

  @override
  Future<Result<List<WeekChampion>>> list({required int limit}) async =>
      Result.ok(rows.where((row) => row.isActive).take(limit).toList());

  @override
  Future<Result<void>> crown({
    required WeekWindow week,
    required WeekChampionToCrown champion,
    required WeekCrownSource source,
    required UserId crownedBy,
    required DateTime crownedAt,
    String? reason,
  }) async {
    _log.add('crown:${champion.userId.value}');
    rows.add(
      WeekChampion(
        week: _week,
        userId: champion.userId,
        displayName: _nameOf(champion.userId.value),
        points: champion.points,
        exactCount: champion.exactCount,
        decidedCount: champion.decidedCount,
        source: source,
        reason: reason,
        crownedAt: crownedAt,
        crownedBy: crownedBy,
      ),
    );
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> replace({
    required WeekWindow week,
    required WeekChampionToCrown champion,
    required String reason,
    required UserId replacedBy,
    required DateTime replacedAt,
  }) async {
    _log.add('replace:${champion.userId.value}');
    return const Result.ok(null);
  }

  @override
  Future<Result<bool>> setPhoto({
    required WeekWindow week,
    required UserId user,
    required List<int> bytes,
    required String mime,
    required DateTime now,
  }) async {
    photoBytes = bytes.length;
    photoMime = mime;
    return Result.ok(photoStored);
  }

  @override
  Future<Result<StoredAvatar?>> photo({
    required WeekWindow week,
    required UserId user,
  }) async => const Result.ok(null);
}

final class _Podium implements WeekPodiumRepository {
  final List<WeekPodiumPlace> places = [];

  @override
  Future<Result<List<WeekPodiumPlace>>> list({required int limit}) async =>
      Result.ok(places.take(limit).toList());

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
  }) async {
    _log.add('podium-replace');
    return const Result.ok(null);
  }
}

final class _Store implements WeekCrownStore {
  @override
  Future<Result<WeekCrownState>> stateOf({
    required WeekWindow week,
    required DateTime now,
    required Duration postponedAfter,
  }) async => const Result.ok(
    WeekCrownState(
      fixtures: 9,
      waiting: 0,
      skipped: 1,
      skippedNames: 'A v B',
      rescore: 0,
    ),
  );

  @override
  Future<Result<List<FixtureRef>>> toRescore(WeekWindow week) async =>
      const Result.ok(<FixtureRef>[]);

  @override
  Future<Result<DateTime?>> resultsWrittenAfter({
    required WeekWindow week,
    required DateTime since,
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

final class _Owner implements OwnerNotices {
  @override
  Future<Result<UserId?>> ownerId() async => const Result.ok(UserId(_owner));

  @override
  Future<Result<bool>> isOwner(UserId user) async =>
      Result.ok(user == const UserId(_owner));

  @override
  Future<Result<void>> tell({
    required String title,
    required String body,
  }) async => const Result.ok(null);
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
    _log.clear();
    readers.weekTotals.addAll([
      _totals(_u1, _p1, points: 30, exact: 10, outcome: 5),
      _totals(_u2, _p2, points: 24, exact: 8, outcome: 6),
      _totals(_u3, _p3, points: 21, exact: 7, outcome: 9),
      _totals(_u4, _p4, points: 18, exact: 6, outcome: 4),
    ]);
  }

  final _Champions champions = _Champions();
  final _Podium podium = _Podium();
  final _Readers readers = _Readers();

  late final OwnerWeeks weeks = OwnerWeeks(
    champions: champions,
    podium: podium,
    store: _Store(),
    board: WeekFinalBoard(
      weekFixtureReader: readers,
      weekTotalsReader: readers,
      participantReader: _Participants(),
    ),
    owner: _Owner(),
    clock: FixedClock(_later),
  );

  late final CompositionRoot root = CompositionRoot.forTesting(
    ownerWeeks: weeks,
  );

  /// U1 and U2 level on every step for the crown, U3 and U4 behind.
  void tie() {
    readers.weekTotals
      ..clear()
      ..addAll([
        _totals(_u1, _p1, points: 30, exact: 10, outcome: 5),
        _totals(_u2, _p2, points: 30, exact: 10, outcome: 5),
        _totals(_u3, _p3, points: 21, exact: 7, outcome: 9),
        _totals(_u4, _p4, points: 18, exact: 6, outcome: 4),
      ]);
  }

  /// A standing crowning of the server's, for [user] on the week.
  void crowned(String user) => champions.rows.add(
    WeekChampion(
      week: _week,
      userId: UserId(user),
      displayName: _nameOf(user),
      points: 30,
      exactCount: 10,
      decidedCount: 20,
      source: WeekCrownSource.auto,
      crownedAt: _later,
      crownedBy: const UserId(_owner),
    ),
  );

  Future<Response> list({
    AuthenticatedUser principal = _ownerSeat,
    HttpMethod method = HttpMethod.get,
  }) => list_route.onRequest(
    wireContext(root: root, principal: principal, method: method),
  );

  Future<Response> read(
    String week, {
    AuthenticatedUser principal = _ownerSeat,
  }) => week_route.onRequest(
    wireContext(root: root, principal: principal, method: HttpMethod.get),
    week,
  );

  Future<Response> crown(
    String week, {
    Object? body,
    AuthenticatedUser principal = _ownerSeat,
    HttpMethod method = HttpMethod.post,
  }) => crown_route.onRequest(
    wireContext(root: root, principal: principal, method: method, body: body),
    week,
  );

  Future<Response> photo(
    String week,
    String user, {
    Map<String, String> headers = const {'content-type': 'image/png'},
    HttpMethod method = HttpMethod.post,
  }) => photo_route.onRequest(
    wireContext(
      root: root,
      principal: _ownerSeat,
      method: method,
      body: <int>[1, 2, 3],
      headers: headers,
    ),
    week,
    user,
  );
}

List<Map<Object?, Object?>> _list(Object? raw) =>
    (raw! as List).cast<Map<Object?, Object?>>();

void main() {
  group('GET /owner/weeks', () {
    test('the latest twelve weeks, the current one first', () async {
      final world = _World();

      final response = await world.list();

      expect(response.statusCode, HttpStatus.ok);
      final body = await decodeBody(response);
      final weeks = _list(body['weeks']);
      expect(weeks, hasLength(12));
      expect(weeks.first['week'], '2026-12-07');
      expect(weeks.first['is_over'], false);
      expect(weeks[1]['week'], '2026-11-30');
      expect(weeks[1]['is_over'], true);
      expect(weeks[1].containsKey('champion'), false);
    });

    test('a crowned week carries its champion and podium', () async {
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

      final weeks = _list((await decodeBody(response))['weeks']);
      final crowned = weeks[1];
      expect((crowned['champion']! as Map)['user_id'], _u1);
      expect((crowned['champion']! as Map)['source'], 'auto');
      expect(_list(crowned['podium']).single['place'], 2);
    });

    test('an admin who is not an owner is refused', () async {
      final response = await _World().list(principal: _otherAdmin);

      expect(response.statusCode, HttpStatus.conflict);
      expect((await decodeBody(response))['code'], 'admin.owner_only');
    });

    test('only GET is answered', () async {
      final response = await _World().list(method: HttpMethod.post);

      expect(response.statusCode, HttpStatus.methodNotAllowed);
    });

    test('a root without the use-case answers unavailable', () async {
      final response = await list_route.onRequest(
        wireContext(
          root: CompositionRoot.forTesting(),
          principal: _ownerSeat,
          method: HttpMethod.get,
        ),
      );

      expect(response.statusCode, HttpStatus.serviceUnavailable);
      expect((await decodeBody(response))['code'], 'weeks.unavailable');
    });
  });

  group('GET /owner/weeks/{week}', () {
    test('one week with its state, its board and the leaders', () async {
      final response = await _World().read('2026-11-30');

      expect(response.statusCode, HttpStatus.ok);
      final body = await decodeBody(response);
      expect(body['week'], '2026-11-30');
      expect(body['is_over'], true);
      expect(body['leader_count'], 1);
      expect((body['state']! as Map)['skipped'], 1);
      final board = _list(body['board']);
      expect(board, hasLength(4));
      expect(board.first['user_id'], _u1);
      expect(body.containsKey('champion'), false);
    });

    test('a malformed, a non-Monday and a future week are refused', () async {
      final world = _World();

      final malformed = await world.read('banana');
      final tuesday = await world.read('2026-12-01');
      final future = await world.read('2026-12-14');

      expect(malformed.statusCode, HttpStatus.badRequest);
      expect((await decodeBody(malformed))['code'], 'week.start_malformed');
      expect((await decodeBody(tuesday))['code'], 'week.not_monday');
      expect(future.statusCode, HttpStatus.badRequest);
      expect((await decodeBody(future))['code'], 'week.not_started');
    });

    test('an admin who is not an owner is refused', () async {
      final response = await _World().read(
        '2026-11-30',
        principal: _otherAdmin,
      );

      expect((await decodeBody(response))['code'], 'admin.owner_only');
    });
  });

  group('POST /owner/weeks/{week}/crown', () {
    test(
      'the owner crowns a player level for the crown, with a reason',
      () async {
        final world = _World()..tie();

        final response = await world.crown(
          '2026-11-30',
          body: {'user_id': _u2, 'reason': 'تعادل على الصدارة'},
        );

        expect(response.statusCode, HttpStatus.ok);
        final body = await decodeBody(response);
        final champion = body['champion']! as Map;
        expect(champion['user_id'], _u2);
        expect(champion['source'], 'owner');
        expect(champion['reason'], 'تعادل على الصدارة');
        expect(body.containsKey('replaced'), false);
        expect(_list(body['history']), hasLength(1));
        expect(_log, ['crown:$_u2']);
      },
    );

    test('a crowned week is final: no second crowning', () async {
      final world = _World()
        ..tie()
        ..crowned(_u1);

      final response = await world.crown(
        '2026-11-30',
        body: {'user_id': _u2, 'reason': 'سبب'},
      );

      expect(response.statusCode, HttpStatus.conflict);
      expect((await decodeBody(response))['code'], 'week.already_crowned');
      expect(_log, isEmpty);
    });

    test('only a player level with the first may be crowned', () async {
      final world = _World();

      final response = await world.crown(
        '2026-11-30',
        body: {'user_id': _u2, 'reason': 'سبب'},
      );

      expect(response.statusCode, HttpStatus.conflict);
      expect((await decodeBody(response))['code'], 'week.not_first');
      expect(_log, isEmpty);
    });

    test(
      'a missing reason or player is refused and nothing is crowned',
      () async {
        final world = _World()..tie();

        final noReason = await world.crown(
          '2026-11-30',
          body: {'user_id': _u2},
        );
        final noUser = await world.crown('2026-11-30', body: {'reason': 'سبب'});

        expect(noReason.statusCode, HttpStatus.badRequest);
        expect((await decodeBody(noReason))['code'], 'week.reason_required');
        expect(noUser.statusCode, HttpStatus.badRequest);
        expect(_log, isEmpty);
      },
    );

    test('the week that is still running is not crowned', () async {
      final world = _World()..tie();

      final response = await world.crown(
        '2026-12-07',
        body: {'user_id': _u2, 'reason': 'سبب'},
      );

      expect(response.statusCode, HttpStatus.conflict);
      expect((await decodeBody(response))['code'], 'week.not_over');
      expect(_log, isEmpty);
    });

    test('a week that has not opened is refused', () async {
      final world = _World()..tie();

      final response = await world.crown(
        '2026-12-14',
        body: {'user_id': _u2, 'reason': 'سبب'},
      );

      expect(response.statusCode, HttpStatus.badRequest);
      expect((await decodeBody(response))['code'], 'week.not_started');
      expect(_log, isEmpty);
    });

    test('an admin who is not an owner crowns nothing', () async {
      final world = _World()..tie();

      final response = await world.crown(
        '2026-11-30',
        body: {'user_id': _u2, 'reason': 'سبب'},
        principal: _otherAdmin,
      );

      expect((await decodeBody(response))['code'], 'admin.owner_only');
      expect(_log, isEmpty);
    });

    test('only POST is answered', () async {
      final response = await _World().crown(
        '2026-11-30',
        method: HttpMethod.get,
      );

      expect(response.statusCode, HttpStatus.methodNotAllowed);
    });
  });

  group('POST /owner/weeks/{week}/photos/{userId}', () {
    test('the picture is stored and the week answered', () async {
      final world = _World()..crowned(_u1);

      final response = await world.photo('2026-11-30', _u1);

      expect(response.statusCode, HttpStatus.ok);
      expect((await decodeBody(response))['week'], '2026-11-30');
      expect(world.champions.photoMime, 'image/png');
      expect(world.champions.photoBytes, greaterThan(0));
    });

    test(
      'no content type, or a type that is not an image, is refused',
      () async {
        final world = _World()..crowned(_u1);

        final missing = await world.photo(
          '2026-11-30',
          _u1,
          headers: const <String, String>{},
        );
        final gif = await world.photo(
          '2026-11-30',
          _u1,
          headers: const {'content-type': 'image/gif'},
        );

        expect(missing.statusCode, HttpStatus.badRequest);
        expect(
          (await decodeBody(missing))['code'],
          'identity.avatar_mime_missing',
        );
        expect(gif.statusCode, HttpStatus.badRequest);
        expect(
          (await decodeBody(gif))['code'],
          'identity.avatar_mime_unsupported',
        );
        expect(world.champions.photoMime, isNull);
      },
    );

    test('a player with no standing place is refused', () async {
      final world = _World()
        ..crowned(_u1)
        ..champions.photoStored = false;

      final response = await world.photo('2026-11-30', _u3);

      expect(response.statusCode, HttpStatus.conflict);
      expect((await decodeBody(response))['code'], 'week.place_not_found');
    });

    test('only POST is answered', () async {
      final response = await _World().photo(
        '2026-11-30',
        _u1,
        method: HttpMethod.get,
      );

      expect(response.statusCode, HttpStatus.methodNotAllowed);
    });
  });
}
