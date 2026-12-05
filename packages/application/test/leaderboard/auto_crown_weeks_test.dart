import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// NK416_07
const _owner = '00000000-0000-4000-8416-0000000000aa';
const _u1 = '00000000-0000-4000-8416-000000000001';
const _u2 = '00000000-0000-4000-8416-000000000002';
const _u3 = '00000000-0000-4000-8416-000000000003';
const _u4 = '00000000-0000-4000-8416-000000000004';
const _p1 = '00000000-0000-4000-8516-000000000001';
const _p2 = '00000000-0000-4000-8516-000000000002';
const _p3 = '00000000-0000-4000-8516-000000000003';
const _p4 = '00000000-0000-4000-8516-000000000004';
const _fWeek = 'c4160000-0000-4000-8000-0000000000f1';
const _fPrior = 'c4160000-0000-4000-8000-0000000000f2';

/// The week of Monday 30 November 2026 (Riyadh), the first of December:
/// Sunday 29 November 21:00 UTC to Sunday 6 December 21:00 UTC.
final WeekWindow _week =
    (WeekWindow.tryParse('2026-11-30') as Ok<WeekWindow>).value;

/// One hour after the week's end: its last match is over.
final DateTime _later = _week.endAt.add(const Duration(hours: 1));

String _nameOf(String id) => 'P${id.substring(35)}';

/// The switches: [on] is the week's crowning; [fails] makes every read
/// fail.
final class _Switches implements OwnerSwitches {
  bool on = true;
  bool fails = false;
  final List<OwnerSwitch> asked = [];

  @override
  Future<Result<bool>> isOn(OwnerSwitch which) async {
    asked.add(which);
    if (fails) {
      return const Result.err(AppError.transient('db.down', 'down'));
    }
    return Result.ok(which == OwnerSwitch.weekCrowning ? on : true);
  }
}

/// Where the week stands, as the store reports it.
final class _Store implements WeekCrownStore {
  WeekCrownState state = WeekCrownState(
    fixtures: 9,
    waiting: 0,
    skipped: 0,
    rescore: 0,
    lastResultAt: _week.endAt.subtract(const Duration(hours: 1)),
  );
  List<FixtureRef> pending = const [];
  DateTime? writtenAfter;
  AppError? failure;
  int stateReads = 0;

  @override
  Future<Result<WeekCrownState>> stateOf({
    required WeekWindow week,
    required DateTime now,
    required Duration postponedAfter,
  }) async {
    stateReads++;
    final scripted = failure;
    if (scripted != null) {
      return Result.err(scripted);
    }
    return Result.ok(state);
  }

  @override
  Future<Result<List<FixtureRef>>> toRescore(WeekWindow week) async =>
      Result.ok(pending);

  @override
  Future<Result<DateTime?>> resultsWrittenAfter({
    required WeekWindow week,
    required DateTime since,
  }) async {
    final written = writtenAfter;
    return Result.ok(
      written != null && written.isAfter(since) ? written : null,
    );
  }
}

/// The standing crownings of the week.
final class _Champions implements WeekChampionRepository {
  final List<WeekChampion> rows = [];
  AppError? crownRefusal;
  int crowned = 0;

  @override
  Future<Result<WeekChampion?>> activeOf(WeekWindow week) async =>
      Result.ok(rows.where((row) => row.isActive).firstOrNull);

  @override
  Future<Result<List<WeekChampion>>> historyOf(WeekWindow week) async =>
      Result.ok(List<WeekChampion>.of(rows));

  @override
  Future<Result<List<WeekChampion>>> list({required int limit}) async =>
      Result.ok(rows.take(limit).toList());

  @override
  Future<Result<void>> crown({
    required WeekWindow week,
    required WeekChampionToCrown champion,
    required WeekCrownSource source,
    required UserId crownedBy,
    required DateTime crownedAt,
    String? reason,
  }) async {
    final refusal = crownRefusal;
    if (refusal != null) {
      return Result.err(refusal);
    }
    crowned++;
    rows.add(
      WeekChampion(
        week: week,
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
  }) async => const Result.ok(null);

  @override
  Future<Result<bool>> setPhoto({
    required WeekWindow week,
    required UserId user,
    required List<int> bytes,
    required String mime,
    required DateTime now,
  }) async => const Result.ok(false);

  @override
  Future<Result<StoredAvatar?>> photo({
    required WeekWindow week,
    required UserId user,
  }) async => const Result.ok(null);
}

/// The standing podium of the week.
final class _Podium implements WeekPodiumRepository {
  final List<WeekPodiumPlace> places = [];
  int sets = 0;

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
  }) async {
    sets++;
    for (final place in places) {
      this.places.add(
        WeekPodiumPlace(
          week: week,
          place: place.place,
          userId: place.userId,
          displayName: _nameOf(place.userId.value),
          points: place.points,
          exactCount: place.exactCount,
          decidedCount: place.decidedCount,
        ),
      );
    }
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> replace({
    required WeekWindow week,
    required List<PodiumPlaceToSet> places,
    required UserId replacedBy,
    required DateTime replacedAt,
  }) async => const Result.ok(null);
}

final class _Notices implements WeekCrownNoticeStore {
  final Set<String> notes = {};

  @override
  Future<Result<bool>> noteOnce({
    required WeekWindow week,
    required String kind,
    required String signature,
  }) async => Result.ok(notes.add('${week.key}|$kind|$signature'));
}

/// The week's fixture and the span before it, with the totals of each.
final class _Readers implements WeekFixtureReader, WeekTotalsReader {
  final List<WeekPlayerTotals> weekTotals = [];
  final List<WeekPlayerTotals> priorTotals = [];

  @override
  Future<Result<List<FixtureRef>>> fixturesBetween({
    required DateTime fromAt,
    required DateTime toAt,
  }) async =>
      Result.ok([FixtureRef(fromAt == _week.startAt ? _fWeek : _fPrior)]);

  @override
  Future<Result<List<WeekPlayerTotals>>> totalsByUser(
    List<FixtureRef> fixtures,
  ) async =>
      Result.ok(fixtures.single.value == _fWeek ? weekTotals : priorTotals);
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
  UserId? id = const UserId(_owner);
  final List<(String, String)> told = [];

  @override
  Future<Result<UserId?>> ownerId() async => Result.ok(id);

  @override
  Future<Result<bool>> isOwner(UserId user) async =>
      Result.ok(id != null && id == user);

  @override
  Future<Result<void>> tell({
    required String title,
    required String body,
  }) async {
    told.add((title, body));
    return const Result.ok(null);
  }
}

WeekPlayerTotals _totals(
  String user,
  String participant, {
  required int points,
  required int exact,
  required int outcome,
  DateTime? joinedAt,
}) =>
    (WeekPlayerTotals.of(
              userId: UserId(user),
              participantId: ParticipantId(participant),
              totalPoints: points,
              fixturesScored: 20,
              exactCount: exact,
              decidedCount: 20,
              outcomeCount: outcome,
              joinedAt: joinedAt,
            )
            as Ok<WeekPlayerTotals>)
        .value;

DateTime _join(int hour) => DateTime.utc(2026, 10, 31, 21 + hour);

final class _World {
  _World() : now = _later {
    // P1 leads; P2, P3 and P4 follow.
    readers.weekTotals.addAll([
      _totals(_u1, _p1, points: 30, exact: 10, outcome: 5, joinedAt: _join(1)),
      _totals(_u2, _p2, points: 24, exact: 8, outcome: 6, joinedAt: _join(2)),
      _totals(_u3, _p3, points: 21, exact: 7, outcome: 9, joinedAt: _join(3)),
      _totals(_u4, _p4, points: 18, exact: 6, outcome: 4, joinedAt: _join(4)),
    ]);
  }

  DateTime now;
  final _Store store = _Store();
  final _Champions champions = _Champions();
  final _Podium podium = _Podium();
  final _Notices notices = _Notices();
  final _Readers readers = _Readers();
  final _Owner owner = _Owner();
  final _Switches switches = _Switches();
  final List<String> rescored = [];

  late final AutoCrownWeeks auto = AutoCrownWeeks(
    store: store,
    champions: champions,
    podium: podium,
    notices: notices,
    board: WeekFinalBoard(
      weekFixtureReader: readers,
      weekTotalsReader: readers,
      participantReader: _Participants(),
    ),
    rescore: ({required String fixtureId}) async {
      rescored.add(fixtureId);
      return const Result.ok(null);
    },
    owner: owner,
    switches: switches,
  );

  Future<Result<List<AutoCrownOutcome>>> call([DateTime? at]) {
    now = at ?? now;
    return auto(now: now);
  }

  Future<List<AutoCrownStep>> run([DateTime? at]) async => [
    for (final outcome
        in ((await call(at)) as Ok<List<AutoCrownOutcome>>).value)
      outcome.step,
  ];

  int told(String kindWord) =>
      owner.told.where((line) => line.$1.contains(kindWord)).length;
}

void main() {
  group('the weeks it looks at', () {
    test('the week that ended, during the three days after it', () {
      expect(AutoCrownWeeks.dueWeeks(_later), [_week]);
      expect(
        AutoCrownWeeks.dueWeeks(_week.endAt.add(const Duration(days: 2))),
        [_week],
      );
    });

    test('nothing once three days have passed', () {
      expect(
        AutoCrownWeeks.dueWeeks(_week.endAt.add(const Duration(days: 3))),
        isEmpty,
      );
      expect(
        AutoCrownWeeks.dueWeeks(_week.endAt.add(const Duration(days: 5))),
        isEmpty,
      );
    });

    test('nothing while the week itself is still running', () {
      expect(
        AutoCrownWeeks.dueWeeks(_week.startAt.add(const Duration(days: 3))),
        isEmpty,
      );
    });

    test('a week is over at its own Monday midnight, Riyadh time', () {
      expect(
        AutoCrownWeeks.dueWeeks(
          _week.endAt.subtract(const Duration(minutes: 1)),
        ),
        isEmpty,
      );
      expect(AutoCrownWeeks.dueWeeks(_week.endAt), [_week]);
    });
  });

  group('crowning', () {
    test('crowns the first with no prize and no reason, as the owner, '
        'and sets the podium', () async {
      final world = _World();

      expect(await world.run(), [AutoCrownStep.crowned]);

      final champion = world.champions.rows.single;
      expect(champion.userId.value, _u1);
      expect(champion.points, 30);
      expect(champion.exactCount, 10);
      expect(champion.decidedCount, 20);
      expect(champion.source, WeekCrownSource.auto);
      expect(champion.reason, isNull);
      expect(champion.crownedBy.value, _owner);
      expect(champion.crownedAt, _later);
      expect(
        [
          for (final place in world.podium.places)
            (place.place, place.userId.value),
        ],
        [(2, _u2), (3, _u3)],
      );
      expect(world.owner.told, hasLength(1));
      expect(world.owner.told.single.$1, contains('2026-11-30'));
      expect(world.owner.told.single.$2, contains('P1'));
    });

    test('a second run changes nothing and tells nothing more', () async {
      final world = _World();
      await world.run();

      expect(await world.run(), [AutoCrownStep.settled]);

      expect(world.champions.crowned, 1);
      expect(world.podium.sets, 1);
      expect(world.owner.told, hasLength(1));
    });

    test(
      'a week with fewer players than places gets the places it has',
      () async {
        final world = _World();
        world.readers.weekTotals
          ..clear()
          ..addAll([
            _totals(
              _u1,
              _p1,
              points: 9,
              exact: 3,
              outcome: 1,
              joinedAt: _join(1),
            ),
            _totals(
              _u2,
              _p2,
              points: 5,
              exact: 1,
              outcome: 2,
              joinedAt: _join(2),
            ),
          ]);

        await world.run();

        expect(world.champions.rows.single.userId.value, _u1);
        expect(
          [for (final place in world.podium.places) place.userId.value],
          [_u2],
        );
      },
    );

    test('a week with no fixture is left alone, silently', () async {
      final world = _World();
      world.store.state = const WeekCrownState(
        fixtures: 0,
        waiting: 0,
        skipped: 0,
        rescore: 0,
      );

      expect(await world.run(), isEmpty);

      expect(world.champions.crowned, 0);
      expect(world.owner.told, isEmpty);
      expect(world.notices.notes, isEmpty);
    });

    test('a week still running is not looked at', () async {
      final world = _World();

      expect(
        await world.run(_week.endAt.subtract(const Duration(hours: 1))),
        isEmpty,
      );

      expect(world.store.stateReads, 0);
      expect(world.champions.crowned, 0);
    });

    test(
      'nobody on the board: the owner is told once and nothing is crowned',
      () async {
        final world = _World();
        world.readers.weekTotals.clear();

        expect(await world.run(), [AutoCrownStep.empty]);
        expect(await world.run(), [AutoCrownStep.empty]);

        expect(world.champions.crowned, 0);
        expect(world.podium.sets, 0);
        expect(world.told('2026-11-30'), 1);
      },
    );

    test('no owner seat is an error, and nothing is crowned', () async {
      final world = _World();
      world.owner.id = null;

      final result = await world.call();

      expect(
        (result as Err<List<AutoCrownOutcome>>).error.code,
        'week.owner_missing',
      );
      expect(world.champions.crowned, 0);
    });

    test('a store that fails fails the run', () async {
      final world = _World();
      world.store.failure = const AppError.transient('db.down', 'down');

      final result = await world.call();

      expect((result as Err<List<AutoCrownOutcome>>).error.code, 'db.down');
      expect(world.champions.crowned, 0);
    });

    test('an owner who crowned it between the read and the write wins, '
        'without an error', () async {
      final world = _World();
      world.champions.crownRefusal = const AppError.invariant(
        'week.already_crowned',
        'already',
      );

      expect(await world.run(), [AutoCrownStep.settled]);
      expect(world.owner.told, isEmpty);
    });

    test('any other refusal of the crowning is reported', () async {
      final world = _World();
      world.champions.crownRefusal = const AppError.invariant(
        'week.player_not_in_week',
        'not in the week',
      );

      final result = await world.call();

      expect(
        (result as Err<List<AutoCrownOutcome>>).error.code,
        'week.player_not_in_week',
      );
    });
  });

  group('waiting', () {
    test('while a match may still be played or its result is coming', () async {
      final world = _World();
      world.store.state = WeekCrownState(
        fixtures: 9,
        waiting: 1,
        waitingNames: 'A x B',
        skipped: 0,
        rescore: 0,
        lastResultAt: _week.endAt.subtract(const Duration(hours: 3)),
      );

      expect(await world.run(), [AutoCrownStep.waiting]);
      expect(world.champions.crowned, 0);

      world.store.state = WeekCrownState(
        fixtures: 9,
        waiting: 0,
        skipped: 1,
        skippedNames: 'A x B',
        rescore: 0,
        lastResultAt: _week.endAt.subtract(const Duration(hours: 3)),
      );

      // A postponed match counts as never played: it holds nothing back, and
      // the owner is told about it.
      expect(await world.run(), [AutoCrownStep.crowned]);
      expect(world.owner.told.single.$2, contains('A x B'));
    });

    test('five minutes after the latest result write', () async {
      final world = _World();
      final written = _later.subtract(const Duration(minutes: 4));
      world.store.state = WeekCrownState(
        fixtures: 9,
        waiting: 0,
        skipped: 0,
        rescore: 0,
        lastResultAt: written,
      );

      expect(await world.run(), [AutoCrownStep.waiting]);
      expect(world.champions.crowned, 0);

      expect(await world.run(written.add(AutoCrownWeeks.settle)), [
        AutoCrownStep.crowned,
      ]);
    });
  });

  group('points not all in', () {
    test(
      'every such result is scored again, and the crowning comes after',
      () async {
        final world = _World();
        world.store
          ..state = WeekCrownState(
            fixtures: 9,
            waiting: 0,
            skipped: 0,
            rescore: 2,
            lastResultAt: _week.endAt.subtract(const Duration(hours: 1)),
          )
          ..pending = const [FixtureRef(_fWeek), FixtureRef(_fPrior)];

        expect(await world.run(), [AutoCrownStep.rescored]);
        expect(world.rescored, [_fWeek, _fPrior]);
        expect(world.champions.crowned, 0);

        world.store
          ..state = WeekCrownState(
            fixtures: 9,
            waiting: 0,
            skipped: 0,
            rescore: 0,
            lastResultAt: _week.endAt.subtract(const Duration(hours: 1)),
          )
          ..pending = const [];

        expect(await world.run(), [AutoCrownStep.crowned]);
      },
    );

    test('a result that never comes out right is reported, not retried '
        'for ever', () async {
      final world = _World();
      world.store
        ..state = WeekCrownState(
          fixtures: 9,
          waiting: 0,
          skipped: 0,
          rescore: 1,
          lastResultAt: _week.endAt.subtract(const Duration(hours: 1)),
        )
        ..pending = const [FixtureRef(_fWeek)];

      for (var i = 0; i < AutoCrownWeeks.maxRescores; i++) {
        expect(await world.run(), [AutoCrownStep.rescored]);
      }
      final result = await world.call();

      expect(
        (result as Err<List<AutoCrownOutcome>>).error.code,
        'champion.rescore_stuck',
      );
      expect(world.rescored, hasLength(AutoCrownWeeks.maxRescores));
      expect(world.champions.crowned, 0);
    });
  });

  group('a tie for first place', () {
    void level(_World world, {DateTime? first, DateTime? second}) {
      world.readers.weekTotals
        ..clear()
        ..addAll([
          _totals(_u1, _p1, points: 30, exact: 10, outcome: 5, joinedAt: first),
          _totals(
            _u2,
            _p2,
            points: 30,
            exact: 10,
            outcome: 5,
            joinedAt: second,
          ),
          _totals(
            _u3,
            _p3,
            points: 12,
            exact: 2,
            outcome: 2,
            joinedAt: _join(3),
          ),
        ]);
    }

    test('is won by the oldest account', () async {
      final world = _World();
      level(world, first: _join(5), second: _join(2));

      expect(await world.run(), [AutoCrownStep.crowned]);

      expect(world.champions.rows.single.userId.value, _u2);
      expect(
        [
          for (final place in world.podium.places)
            (place.place, place.userId.value),
        ],
        [(2, _u1), (3, _u3)],
      );
    });

    test(
      'the points held before the week come first, as the owner decided',
      () async {
        final world = _World();
        level(world, first: _join(1), second: _join(5));
        world.readers.priorTotals.addAll([
          _totals(_u1, _p1, points: 40, exact: 0, outcome: 0),
          _totals(_u2, _p2, points: 90, exact: 0, outcome: 0),
        ]);

        expect(await world.run(), [AutoCrownStep.crowned]);

        // P2 is the younger account but held more before the week.
        expect(world.champions.rows.single.userId.value, _u2);
      },
    );

    test(
      'with ages equal or unknown it is left to the owner, told once',
      () async {
        final world = _World();
        level(world, first: _join(2), second: _join(2));

        expect(await world.run(), [AutoCrownStep.tie]);
        expect(await world.run(), [AutoCrownStep.tie]);

        expect(world.champions.crowned, 0);
        expect(world.podium.sets, 0);
        expect(world.owner.told, hasLength(1));
        expect(world.owner.told.single.$2, contains('P1'));
        expect(world.owner.told.single.$2, contains('P2'));

        // An age that is not known leaves it to the owner too.
        final unknown = _World();
        level(unknown, first: _join(2));

        expect(await unknown.run(), [AutoCrownStep.tie]);
        expect(unknown.champions.crowned, 0);
      },
    );

    test('once the owner crowned one, the podium follows', () async {
      final world = _World();
      level(world, first: _join(2), second: _join(2));
      await world.run();
      world.champions.rows.add(
        WeekChampion(
          week: _week,
          userId: const UserId(_u2),
          displayName: 'P2',
          points: 30,
          exactCount: 10,
          decidedCount: 10,
          source: WeekCrownSource.owner,
          reason: 'the better week by the record',
          crownedAt: _later.add(const Duration(minutes: 10)),
          crownedBy: const UserId(_owner),
        ),
      );

      expect(await world.run(_later.add(const Duration(minutes: 12))), [
        AutoCrownStep.settled,
      ]);

      expect(
        [
          for (final place in world.podium.places)
            (place.place, place.userId.value),
        ],
        [(2, _u1), (3, _u3)],
      );
    });
  });

  group('the owners switch', () {
    test('off, the week is held: nothing scored, nothing crowned, '
        'the owner told once', () async {
      final world = _World();
      world.switches.on = false;
      world.store
        ..state = WeekCrownState(
          fixtures: 9,
          waiting: 0,
          skipped: 0,
          rescore: 2,
          lastResultAt: _week.endAt.subtract(const Duration(hours: 1)),
        )
        ..pending = const [FixtureRef(_fWeek)];

      expect(await world.run(), [AutoCrownStep.held]);
      expect(await world.run(), [AutoCrownStep.held]);

      expect(world.rescored, isEmpty);
      expect(world.champions.crowned, 0);
      expect(world.owner.told, hasLength(1));
      expect(world.switches.asked.toSet(), {OwnerSwitch.weekCrowning});
    });

    test('turned on again, the week is crowned', () async {
      final world = _World();
      world.switches.on = false;
      await world.run();

      world.switches.on = true;

      expect(await world.run(), [AutoCrownStep.crowned]);
    });

    test(
      'a switch that cannot be read fails the run, and crowns nothing',
      () async {
        final world = _World();
        world.switches.fails = true;

        final result = await world.call();

        expect((result as Err<List<AutoCrownOutcome>>).error.code, 'db.down');
        expect(world.champions.crowned, 0);
        expect(world.owner.told, isEmpty);
      },
    );

    test('a week with no fixture is not held either', () async {
      final world = _World();
      world.switches.on = false;
      world.store.state = const WeekCrownState(
        fixtures: 0,
        waiting: 0,
        skipped: 0,
        rescore: 0,
      );

      expect(await world.run(), isEmpty);
      expect(world.owner.told, isEmpty);
    });

    test('a week already crowned goes on while it is off', () async {
      final world = _World();
      await world.run();
      world.switches.on = false;

      expect(await world.run(), [AutoCrownStep.settled]);
    });

    test('no switch wired: nothing is held', () async {
      final world = _World();
      final auto = AutoCrownWeeks(
        store: world.store,
        champions: world.champions,
        podium: world.podium,
        notices: world.notices,
        board: WeekFinalBoard(
          weekFixtureReader: world.readers,
          weekTotalsReader: world.readers,
          participantReader: _Participants(),
        ),
        rescore: ({required String fixtureId}) async => const Result.ok(null),
        owner: world.owner,
      );

      final result = await auto(now: _later);

      expect(
        (result as Ok<List<AutoCrownOutcome>>).value.single.step,
        AutoCrownStep.crowned,
      );
    });
  });

  group('after the crowning', () {
    test(
      'a result that changes the first three is told once per order',
      () async {
        final world = _World();
        await world.run();
        expect(world.owner.told, hasLength(1));

        // A late correction hands P2 the lead.
        world.readers.weekTotals
          ..clear()
          ..addAll([
            _totals(
              _u1,
              _p1,
              points: 22,
              exact: 8,
              outcome: 5,
              joinedAt: _join(1),
            ),
            _totals(
              _u2,
              _p2,
              points: 24,
              exact: 8,
              outcome: 6,
              joinedAt: _join(2),
            ),
            _totals(
              _u3,
              _p3,
              points: 21,
              exact: 7,
              outcome: 9,
              joinedAt: _join(3),
            ),
          ]);
        world.store.writtenAfter = _later.add(const Duration(hours: 2));

        expect(await world.run(_later.add(const Duration(hours: 3))), [
          AutoCrownStep.changed,
        ]);
        expect(world.owner.told, hasLength(2));
        expect(world.owner.told.last.$1, contains('2026-11-30'));

        // The same write is not compared, nor told, again.
        expect(await world.run(_later.add(const Duration(hours: 4))), [
          AutoCrownStep.settled,
        ]);
        expect(world.owner.told, hasLength(2));

        // The crowning and the podium stay as they were: the server never
        // changes them.
        expect(world.champions.rows.single.userId.value, _u1);
        expect(world.podium.places, hasLength(2));
      },
    );

    test(
      'a result that changes nothing in the first three tells nothing',
      () async {
        final world = _World();
        await world.run();
        world.store.writtenAfter = _later.add(const Duration(hours: 2));

        expect(await world.run(_later.add(const Duration(hours: 3))), [
          AutoCrownStep.settled,
        ]);
        expect(world.owner.told, hasLength(1));
      },
    );

    test('a crowning the owner made is his decision: later results are not '
        'second-guessed', () async {
      final world = _World();
      world.champions.rows.add(
        WeekChampion(
          week: _week,
          userId: const UserId(_u2),
          displayName: 'P2',
          points: 24,
          exactCount: 8,
          decidedCount: 10,
          source: WeekCrownSource.owner,
          reason: 'a correction the board does not show',
          crownedAt: _later,
          crownedBy: const UserId(_owner),
        ),
      );
      world.store.writtenAfter = _later.add(const Duration(hours: 2));

      expect(await world.run(_later.add(const Duration(hours: 3))), [
        AutoCrownStep.settled,
      ]);

      // The podium is set around the owner's champion, and told once.
      expect(
        [
          for (final place in world.podium.places)
            (place.place, place.userId.value),
        ],
        [(2, _u1), (3, _u3)],
      );
      expect(world.owner.told, hasLength(1));
      expect(world.owner.told.single.$1, contains('2026-11-30'));
    });

    test('a podium that is already set is not set again', () async {
      final world = _World();
      await world.run();
      world.champions.rows.clear();
      world.champions.rows.add(
        WeekChampion(
          week: _week,
          userId: const UserId(_u1),
          displayName: 'P1',
          points: 30,
          exactCount: 10,
          decidedCount: 10,
          source: WeekCrownSource.auto,
          crownedAt: _later,
          crownedBy: const UserId(_owner),
        ),
      );

      await world.run();

      expect(world.podium.sets, 1);
    });
  });
}
