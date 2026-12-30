import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

const _me = AuthenticatedUser(
  userId: UserId('00000000-0000-4000-8000-0000000000aa'),
  role: PlatformRole.user,
);
const _other = AuthenticatedUser(
  userId: UserId('00000000-0000-4000-8000-0000000000bb'),
  role: PlatformRole.user,
);

const _m1 = 'a0000000-0000-4000-8000-000000000001';
const _m2 = 'a0000000-0000-4000-8000-000000000002';
const _m3 = 'a0000000-0000-4000-8000-000000000003';

// The week of Monday 2027-02-01: Tuesday noon, and a Wednesday kickoff.
final DateTime _tuesday = DateTime.utc(2027, 2, 2, 9);
final DateTime _wednesday = DateTime.utc(2027, 2, 3, 18);

final class _Clock implements Clock {
  DateTime now = _tuesday;

  @override
  DateTime nowUtc() => now;
}

final class _Gate implements TrebleGate {
  Result<bool> answer = const Result.ok(true);

  @override
  Future<Result<bool>> isOpen() async => answer;
}

final class _Fixtures implements TrebleFixtureReader {
  final Map<String, TrebleFixture> all = {};

  void put(
    String id,
    String home,
    String away, {
    DateTime? kickoffAt,
    DateTime? hiddenAt,
    bool isTest = false,
    int? homeGoals,
    int? awayGoals,
  }) {
    all[id] = TrebleFixture(
      fixture: FixtureRef(id),
      isTest: isTest,
      match: TrebleMatch(
        homeTeamKey: home,
        awayTeamKey: away,
        kickoffAt: kickoffAt ?? _wednesday,
        hiddenAt: hiddenAt,
        homeGoals: homeGoals,
        awayGoals: awayGoals,
      ),
    );
  }

  @override
  Future<Result<List<TrebleFixture>>> fixturesKickingOff({
    required DateTime fromAt,
    required DateTime toAt,
  }) async => Result.ok([
    for (final found in all.values)
      if (!found.match.kickoffAt.isBefore(fromAt) &&
          found.match.kickoffAt.isBefore(toAt))
        found,
  ]);

  @override
  Future<Result<List<TrebleFixture>>> fixturesByRef(
    List<FixtureRef> fixtures,
  ) async => Result.ok([
    for (final ref in fixtures)
      if (all[ref.value] != null) all[ref.value]!,
  ]);
}

final class _Store implements TreblePickStore {
  final Map<String, Map<TrebleSlot, TreblePick>> rows = {};

  @override
  Future<Result<List<TreblePick>>> picksOf({
    required UserId userId,
    required WeekWindow week,
  }) async => Result.ok([...?rows['${userId.value}/${week.key}']?.values]);

  @override
  Future<Result<void>> save({
    required UserId userId,
    required WeekWindow week,
    required TreblePick pick,
    TreblePick? replacing,
  }) async {
    final slots = rows.putIfAbsent('${userId.value}/${week.key}', () => {});
    if (!identical(slots[pick.slot], replacing)) {
      return const Result.err(
        AppError.invariant('treble.slot_locked', 'This slot is locked'),
      );
    }
    slots[pick.slot] = pick;
    return const Result.ok(null);
  }
}

void main() {
  late _Clock clock;
  late _Gate gate;
  late _Fixtures fixtures;
  late _Store store;
  late ChooseTrebleSlot choose;
  late GetWeeklyTreble read;

  setUp(() {
    clock = _Clock();
    gate = _Gate();
    fixtures = _Fixtures()
      ..put(_m1, 'alpha', 'bravo')
      ..put(_m2, 'charlie', 'delta')
      ..put(_m3, 'echo', 'foxtrot');
    store = _Store();
    choose = ChooseTrebleSlot(
      pickStore: store,
      fixtureReader: fixtures,
      gate: gate,
      clock: clock,
    );
    read = GetWeeklyTreble(
      pickStore: store,
      fixtureReader: fixtures,
      gate: gate,
      clock: clock,
    );
  });

  Future<String> pick(String slot, String id, [String? side]) async =>
      switch (await choose(
        principal: _me,
        slot: slot,
        fixtureId: id,
        side: side,
      )) {
        Ok<TreblePick>() => 'ok',
        Err<TreblePick>(:final error) => error.code,
      };

  Future<WeeklyTrebleView> view([AuthenticatedUser who = _me]) async =>
      (await read(principal: who, weekStart: '2027-02-01')
              as Ok<WeeklyTrebleView>)
          .value;

  test('a pick takes the server time and the side team', () async {
    expect(await pick('winner', _m1, 'away'), 'ok');

    final slot = (await view()).sheet.slots[TrebleSlot.winner]!;
    expect(slot.pick.teamKey, 'bravo');
    expect(slot.pick.confirmedAt, _tuesday);
    expect(slot.pick.kickoffAtPick, _wednesday);
    expect(slot.state, TrebleSlotState.pending);
  });

  test('a confirmed slot cannot be changed', () async {
    await pick('winner', _m1, 'home');
    expect(await pick('winner', _m2, 'home'), 'treble.slot_locked');
  });

  test('a team fills one slot a week, three goals holds both', () async {
    await pick('winner', _m1, 'home');
    expect(await pick('clean_sheet', _m1, 'home'), 'treble.team_taken');
    expect(await pick('three_goals', _m1), 'treble.team_taken');
    expect(await pick('three_goals', _m2), 'ok');
    expect(await pick('clean_sheet', _m2, 'away'), 'treble.team_taken');
    expect(await pick('clean_sheet', _m3, 'away'), 'ok');
  });

  test('the side must fit the slot', () async {
    expect(await pick('winner', _m1), 'treble.side_invalid');
    expect(await pick('three_goals', _m1, 'home'), 'treble.side_invalid');
    expect(await pick('corners', _m1), 'treble.slot_unknown');
  });

  test('nothing is taken before the first week', () async {
    // NKtrbd1: the week of Monday 2027-01-04, one before the first.
    clock.now = DateTime.utc(2027, 1, 5, 9);
    fixtures.put(_m1, 'alpha', 'bravo', kickoffAt: DateTime.utc(2027, 1, 6));
    expect(await pick('winner', _m1, 'home'), 'treble.not_started');
  });

  test('a started, hidden, test or other week match is refused', () async {
    fixtures
      ..put(_m1, 'alpha', 'bravo', kickoffAt: _tuesday)
      ..put(_m2, 'charlie', 'delta', hiddenAt: _tuesday)
      ..put(_m3, 'echo', 'foxtrot', isTest: true);
    expect(await pick('winner', _m1, 'home'), 'treble.fixture_started');
    expect(await pick('winner', _m2, 'home'), 'treble.fixture_unavailable');
    expect(await pick('winner', _m3, 'home'), 'treble.fixture_unavailable');
    expect((await view()).choosable, isEmpty);

    fixtures.put(_m1, 'alpha', 'bravo', kickoffAt: DateTime.utc(2027, 2, 10));
    expect(await pick('winner', _m1, 'home'), 'treble.fixture_not_in_week');
  });

  test('a closed or unreadable switch takes no new pick', () async {
    gate.answer = const Result.ok(false);
    expect(await pick('winner', _m1, 'home'), 'treble.closed');
    gate.answer = const Result.err(AppError.transient('db.down', 'down'));
    expect(await pick('winner', _m1, 'home'), 'treble.closed');
    expect((await view()).canPick, isFalse);
  });

  test('closing the switch keeps what was confirmed, and its points', () async {
    await pick('winner', _m1, 'home');
    await pick('clean_sheet', _m2, 'home');
    await pick('three_goals', _m3);
    gate.answer = const Result.ok(false);
    clock.now = DateTime.utc(2027, 2, 9);
    fixtures
      ..put(_m1, 'alpha', 'bravo', homeGoals: 1, awayGoals: 0)
      ..put(_m2, 'charlie', 'delta', homeGoals: 2, awayGoals: 0)
      ..put(_m3, 'echo', 'foxtrot', homeGoals: 2, awayGoals: 1);

    final closed = await view();
    expect(closed.sheet.points, 3);
    expect(closed.canPick, isFalse);
    expect(closed.choosable, isEmpty);
  });

  test('a match moved to a later day reopens its slot', () async {
    await pick('winner', _m1, 'home');
    fixtures.put(_m1, 'alpha', 'bravo', kickoffAt: DateTime.utc(2027, 2, 4));

    expect(await pick('winner', _m2, 'home'), 'ok');
    final slot = (await view()).sheet.slots[TrebleSlot.winner]!;
    expect(slot.pick.teamKey, 'charlie');
  });

  test('a postponed match that has started keeps its slot locked', () async {
    await pick('winner', _m1, 'home');
    final later = DateTime.utc(2027, 2, 4, 18);
    fixtures
      ..put(_m1, 'alpha', 'bravo', kickoffAt: later)
      ..put(_m2, 'charlie', 'delta', kickoffAt: DateTime.utc(2027, 2, 6));
    clock.now = later;

    expect(await pick('winner', _m2, 'home'), 'treble.slot_locked');
  });

  test('nobody reads another player through their own treble', () async {
    await pick('winner', _m1, 'home');
    expect((await view(_other)).sheet.slots, isEmpty);
  });
}
