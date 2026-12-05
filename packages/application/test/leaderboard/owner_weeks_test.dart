import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// NK417_08
const _owner = '00000000-0000-4000-8417-0000000000aa';
const _admin = '00000000-0000-4000-8417-0000000000bb';
const _player = '00000000-0000-4000-8417-0000000000cc';
const _u1 = '00000000-0000-4000-8417-000000000001';
const _u2 = '00000000-0000-4000-8417-000000000002';
const _u3 = '00000000-0000-4000-8417-000000000003';
const _u4 = '00000000-0000-4000-8417-000000000004';
const _stranger = '00000000-0000-4000-8417-000000000009';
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
const _plainPlayer = AuthenticatedUser(
  userId: UserId(_player),
  role: PlatformRole.user,
);

/// The week of Monday 30 November 2026 (Riyadh): Sunday 29 November 21:00 UTC
/// to Sunday 6 December 21:00 UTC.
final WeekWindow _week =
    (WeekWindow.tryParse('2026-11-30') as Ok<WeekWindow>).value;

/// One hour after the week's end: its last match is over.
final DateTime _later = _week.endAt.add(const Duration(hours: 1));

String _nameOf(String id) => 'P${id.substring(35)}';

AppError _error<T>(Result<T> result) => (result as Err<T>).error;

T _value<T>(Result<T> result) => (result as Ok<T>).value;

final class _Clock implements Clock {
  _Clock(this.now);

  DateTime now;

  @override
  DateTime nowUtc() => now;
}

/// What the world did, in order.
final List<String> _log = [];

final class _Champions implements WeekChampionRepository {
  final List<WeekChampion> rows = [];
  AppError? replaceRefusal;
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
    rows.add(_row(champion, source, crownedBy, crownedAt, reason));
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
    final refusal = replaceRefusal;
    if (refusal != null) {
      return Result.err(refusal);
    }
    _log.add('replace:${champion.userId.value}');
    final old = _active!;
    rows[rows.indexOf(old)] = WeekChampion(
      week: old.week,
      userId: old.userId,
      displayName: old.displayName,
      points: old.points,
      exactCount: old.exactCount,
      decidedCount: old.decidedCount,
      source: old.source,
      reason: old.reason,
      crownedAt: old.crownedAt,
      crownedBy: old.crownedBy,
      supersededAt: replacedAt,
      supersededBy: replacedBy,
    );
    rows.add(
      _row(champion, WeekCrownSource.owner, replacedBy, replacedAt, reason),
    );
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

  WeekChampion _row(
    WeekChampionToCrown champion,
    WeekCrownSource source,
    UserId by,
    DateTime at,
    String? reason,
  ) => WeekChampion(
    week: _week,
    userId: champion.userId,
    displayName: _nameOf(champion.userId.value),
    points: champion.points,
    exactCount: champion.exactCount,
    decidedCount: champion.decidedCount,
    source: source,
    reason: reason,
    crownedAt: at,
    crownedBy: by,
  );
}

final class _Podium implements WeekPodiumRepository {
  List<WeekPodiumPlace> places = [];

  void stand(int place, String user, int points) => places.add(
    WeekPodiumPlace(
      week: _week,
      place: place,
      userId: UserId(user),
      displayName: _nameOf(user),
      points: points,
      exactCount: 5,
      decidedCount: 20,
    ),
  );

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
    _log.add(
      'podium:${places.map((p) => '${p.place}:${p.userId.value}').join(',')}',
    );
    this.places = [
      for (final place in places)
        WeekPodiumPlace(
          week: week,
          place: place.place,
          userId: place.userId,
          displayName: _nameOf(place.userId.value),
          points: place.points,
          exactCount: place.exactCount,
          decidedCount: place.decidedCount,
        ),
    ];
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

  final _Clock clock = _Clock(_later);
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
    clock: clock,
  );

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

  Future<Result<OwnerWeekCrowned>> crown(
    String user, {
    String? reason = 'سبب',
    AuthenticatedUser principal = _ownerSeat,
    String week = '2026-11-30',
  }) => weeks.crown(
    principal: principal,
    week: week,
    userId: user,
    reason: reason,
  );
}

void main() {
  group('who may', () {
    test('an admin who is not an owner reads and changes nothing', () async {
      final world = _World();

      expect(
        _error(await world.weeks.list(principal: _otherAdmin)).code,
        'admin.owner_only',
      );
      expect(
        _error(
          await world.weeks.get(principal: _otherAdmin, week: '2026-11-30'),
        ).code,
        'admin.owner_only',
      );
      expect(
        _error(await world.crown(_u2, principal: _otherAdmin)).code,
        'admin.owner_only',
      );
      expect(_log, isEmpty);
    });

    test('a plain player is refused by the role gate', () async {
      final world = _World();

      expect(
        _error(await world.crown(_u2, principal: _plainPlayer)).code,
        'auth.insufficient_role',
      );
      expect(
        _error(
          await world.weeks.setPhoto(
            principal: _plainPlayer,
            week: '2026-11-30',
            userId: _u2,
            bytes: const [1, 2, 3],
            mime: 'image/png',
          ),
        ).code,
        'auth.insufficient_role',
      );
    });
  });

  group('the list', () {
    test('twelve weeks, the current one first, each with its places', () async {
      final world = _World()
        ..crowned(_u1)
        ..podium.stand(2, _u2, 24)
        ..podium.stand(3, _u3, 21);

      final listed = _value(await world.weeks.list(principal: _ownerSeat));

      expect(listed, hasLength(OwnerWeeks.listedWeeks));
      expect(listed.first.week.key, '2026-12-07');
      expect(listed.first.isOver, isFalse);
      expect(listed.first.champion, isNull);
      expect(listed.first.podium, isEmpty);

      final crowned = listed[1];
      expect(crowned.week.key, '2026-11-30');
      expect(crowned.isOver, isTrue);
      expect(crowned.champion!.userId.value, _u1);
      expect(crowned.podium.map((place) => place.place), [2, 3]);
      expect(listed[2].week.key, '2026-11-23');
    });
  });

  group('one week', () {
    test('where it stands, its board and who leads', () async {
      final world = _World();

      final detail = _value(
        await world.weeks.get(principal: _ownerSeat, week: '2026-11-30'),
      );

      expect(detail.isOver, isTrue);
      expect(detail.state.fixtures, 9);
      expect(detail.state.skippedNames, 'A v B');
      expect(detail.champion, isNull);
      expect(detail.history, isEmpty);
      expect(detail.board.map((line) => line.userId.value), [
        _u1,
        _u2,
        _u3,
        _u4,
      ]);
      expect(detail.leaderCount, 1);
    });

    test(
      'refuses a start that is not a Monday, not a date, or not yet',
      () async {
        final world = _World();

        expect(
          _error(
            await world.weeks.get(principal: _ownerSeat, week: '2026-12-01'),
          ).code,
          'week.not_monday',
        );
        expect(
          _error(
            await world.weeks.get(principal: _ownerSeat, week: '2026-13-45'),
          ).code,
          'week.start_malformed',
        );
        expect(
          _error(
            await world.weeks.get(principal: _ownerSeat, week: '2026-12-14'),
          ).code,
          'week.not_started',
        );
      },
    );
  });

  group('crowning', () {
    test('crowns a player of the week with the reason, as the owner', () async {
      final world = _World();

      final crowned = _value(
        await world.crown(_u2, reason: '  الحكم ألغى هدفه  '),
      );

      expect(crowned.replaced, isFalse);
      final row = world.champions.rows.single;
      expect(row.userId.value, _u2);
      expect(row.source, WeekCrownSource.owner);
      expect(row.reason, 'الحكم ألغى هدفه');
      expect(row.crownedBy.value, _owner);
      expect(row.points, 24);
      expect(row.exactCount, 8);
      expect(row.decidedCount, 20);
      expect(row.crownedAt, _later);
      expect(_log, ['crown:$_u2']);
      expect(crowned.detail.champion!.userId.value, _u2);
    });

    test('a reason is mandatory and at most 500 characters', () async {
      final world = _World();

      expect(
        _error(await world.crown(_u2, reason: null)).code,
        'week.reason_required',
      );
      expect(
        _error(await world.crown(_u2, reason: '   ')).code,
        'week.reason_required',
      );
      expect(
        _error(await world.crown(_u2, reason: 'ا' * 501)).code,
        'week.reason_too_long',
      );
      expect(
        _value(await world.crown(_u2, reason: 'ا' * 500)).replaced,
        isFalse,
      );
    });

    test('not before the week is over, nor before it opens', () async {
      final world = _World();

      world.clock.now = _week.startAt.add(const Duration(days: 3));
      expect(_error(await world.crown(_u2)).code, 'week.not_over');

      world.clock.now = _week.startAt.subtract(const Duration(days: 1));
      expect(_error(await world.crown(_u2)).code, 'week.not_started');
      expect(_log, isEmpty);
    });

    test('only a player of the week, and not twice the same', () async {
      final world = _World()..crowned(_u1);

      expect(
        _error(await world.crown(_stranger)).code,
        'week.player_not_in_week',
      );
      expect(_error(await world.crown(_u1)).code, 'week.same_champion');
      expect(_log, isEmpty);
    });

    test('replaces the standing champion and archives his crowning', () async {
      final world = _World()..crowned(_u1);

      final crowned = _value(await world.crown(_u4));

      expect(crowned.replaced, isTrue);
      expect(_log, ['replace:$_u4']);
      expect(world.champions.rows, hasLength(2));
      expect(world.champions.rows.first.isActive, isFalse);
      expect(crowned.detail.champion!.userId.value, _u4);
      expect(crowned.detail.history, hasLength(2));
    });

    test('a player on the podium leaves it before he is crowned', () async {
      final world = _World()
        ..crowned(_u1)
        ..podium.stand(2, _u2, 24)
        ..podium.stand(3, _u3, 21);

      final crowned = _value(await world.crown(_u3));

      expect(_log, ['podium:2:$_u2', 'replace:$_u3']);
      expect(crowned.detail.podium.map((place) => place.userId.value), [_u2]);
      expect(crowned.detail.champion!.userId.value, _u3);
    });

    test('a crowning that fails leaves the place vacated, and the same '
        'request then goes through', () async {
      final world = _World()
        ..crowned(_u1)
        ..podium.stand(2, _u2, 24)
        ..podium.stand(3, _u3, 21);
      world.champions.replaceRefusal = const AppError.invariant(
        'week.player_on_podium',
        'refused',
      );

      expect(_error(await world.crown(_u3)).code, 'week.player_on_podium');
      expect(world.champions.rows.single.userId.value, _u1);
      expect(world.podium.places.map((place) => place.userId.value), [_u2]);

      world.champions.replaceRefusal = null;
      expect(_value(await world.crown(_u3)).replaced, isTrue);
      expect(_log, ['podium:2:$_u2', 'replace:$_u3']);
    });
  });

  group('the picture', () {
    test('is stored and the week answered as it stands', () async {
      final world = _World()..crowned(_u1);

      final detail = _value(
        await world.weeks.setPhoto(
          principal: _ownerSeat,
          week: '2026-11-30',
          userId: _u1,
          bytes: const [1, 2, 3, 4],
          mime: 'image/png',
        ),
      );

      expect(world.champions.photoBytes, 4);
      expect(world.champions.photoMime, 'image/png');
      expect(detail.champion!.userId.value, _u1);
    });

    test('a player with no standing place has none', () async {
      final world = _World();
      world.champions.photoStored = false;

      expect(
        _error(
          await world.weeks.setPhoto(
            principal: _ownerSeat,
            week: '2026-11-30',
            userId: _u2,
            bytes: const [1, 2, 3],
            mime: 'image/png',
          ),
        ).code,
        'week.place_not_found',
      );
    });

    test('follows the avatar rules', () async {
      final world = _World();

      expect(
        _error(
          await world.weeks.setPhoto(
            principal: _ownerSeat,
            week: '2026-11-30',
            userId: _u1,
            bytes: const [1, 2, 3],
            mime: 'image/gif',
          ),
        ).code,
        'identity.avatar_mime_unsupported',
      );
      expect(
        _error(
          await world.weeks.setPhoto(
            principal: _ownerSeat,
            week: '2026-11-30',
            userId: _u1,
            bytes: const [],
            mime: 'image/png',
          ),
        ).code,
        'identity.avatar_empty',
      );
      expect(world.champions.photoMime, isNull);
    });
  });
}
