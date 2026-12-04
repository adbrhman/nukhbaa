import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

const _me = '00000000-0000-4000-8415-0000000000aa';
const _u1 = '00000000-0000-4000-8415-000000000001';
const _u2 = '00000000-0000-4000-8415-000000000002';
const _p1 = '00000000-0000-4000-8515-000000000001';
const _p2 = '00000000-0000-4000-8515-000000000002';
const _fixture = 'c4150000-0000-4000-8000-000000000001';

const _player = AuthenticatedUser(userId: UserId(_me), role: PlatformRole.user);

final class _OneFixture implements WeekFixtureReader {
  @override
  Future<Result<List<FixtureRef>>> fixturesBetween({
    required DateTime fromAt,
    required DateTime toAt,
  }) async => const Result.ok([FixtureRef(_fixture)]);
}

final class _TwoPlayers implements WeekTotalsReader {
  @override
  Future<Result<List<WeekPlayerTotals>>> totalsByUser(
    List<FixtureRef> fixtures,
  ) async => Result.ok([_line(_u1, _p1, 3), _line(_u2, _p2, 5)]);
}

WeekPlayerTotals _line(String user, String participant, int points) =>
    (WeekPlayerTotals.of(
              userId: UserId(user),
              participantId: ParticipantId(participant),
              totalPoints: points,
              fixturesScored: 1,
              exactCount: 0,
              decidedCount: 1,
            )
            as Ok<WeekPlayerTotals>)
        .value;

final class _Participants implements ParticipantReader {
  @override
  Future<Result<Participant?>> findParticipantById(ParticipantId id) async =>
      const Result.ok(null);

  @override
  Future<Result<Map<String, String>>> findDisplayNames(
    List<ParticipantId> ids,
  ) async => Result.ok({for (final id in ids) id.value: 'n-${id.value}'});

  @override
  Future<Result<Map<String, ParticipantAvatarRef>>> findAvatarRefs(
    List<ParticipantId> ids,
  ) async => const Result.ok({});
}

GetWeekBoard _useCase() => GetWeekBoard(
  weekFinalBoard: WeekFinalBoard(
    weekFixtureReader: _OneFixture(),
    weekTotalsReader: _TwoPlayers(),
    participantReader: _Participants(),
  ),
);

Matcher _refusedWith(String code) =>
    isA<Err<WeekBoard>>().having((err) => err.error.code, 'code', code);

void main() {
  // Wednesday 2 December 2026, midday: the week of Monday 30 November.
  final DateTime now = DateTime.utc(2026, 12, 2, 12);

  test('without a start it reads the week of now', () async {
    final result = await _useCase()(principal: _player, now: now);

    final week = (result as Ok<WeekBoard>).value;
    expect(week.window.key, '2026-11-30');
    expect(week.entries.map((e) => e.userId.value), [_u2, _u1]);
  });

  test('a past week can be read by its Monday', () async {
    final result = await _useCase()(
      principal: _player,
      now: now,
      start: '2026-11-23',
    );

    expect((result as Ok<WeekBoard>).value.window.key, '2026-11-23');
  });

  test('a week that has not opened is refused', () async {
    final result = await _useCase()(
      principal: _player,
      now: now,
      start: '2026-12-07',
    );

    expect(result, _refusedWith('week.not_started'));
  });

  test('a week opens at its first instant, Riyadh Monday midnight', () async {
    final useCase = _useCase();

    final before = await useCase(
      principal: _player,
      now: DateTime.utc(2026, 12, 6, 20, 59),
      start: '2026-12-07',
    );
    final at = await useCase(
      principal: _player,
      now: DateTime.utc(2026, 12, 6, 21),
      start: '2026-12-07',
    );

    expect(before, _refusedWith('week.not_started'));
    expect(at, isA<Ok<WeekBoard>>());
  });

  test('a start that is not a Monday is refused', () async {
    final result = await _useCase()(
      principal: _player,
      now: now,
      start: '2026-12-01',
    );

    expect(result, _refusedWith('week.not_monday'));
  });

  test('a start that is not a real date is refused', () async {
    final useCase = _useCase();

    expect(
      await useCase(principal: _player, now: now, start: '2026-13-01'),
      _refusedWith('week.start_malformed'),
    );
    expect(
      await useCase(principal: _player, now: now, start: 'last week'),
      _refusedWith('week.start_malformed'),
    );
  });
}
