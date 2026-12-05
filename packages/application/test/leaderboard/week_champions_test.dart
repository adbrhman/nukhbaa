import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// NK418a_02
const _me = '00000000-0000-4000-8418-0000000000aa';
const _u1 = '00000000-0000-4000-8418-000000000001';
const _u2 = '00000000-0000-4000-8418-000000000002';
const _owner = '00000000-0000-4000-8418-0000000000bb';

const _player = AuthenticatedUser(userId: UserId(_me), role: PlatformRole.user);

/// The week of Monday 30 November 2026 (Riyadh): Sunday 29 November 21:00 UTC
/// to Sunday 6 December 21:00 UTC.
final WeekWindow _week =
    (WeekWindow.tryParse('2026-11-30') as Ok<WeekWindow>).value;

String? _codeOf<T>(Result<T> result) => switch (result) {
  Ok<T>() => null,
  Err<T>(:final error) => error.code,
};

final class _Champions implements WeekChampionRepository {
  final List<WeekChampion> rows = [];
  int? askedLimit;
  WeekWindow? photoWeek;
  UserId? photoUser;
  StoredAvatar? stored;
  int photoCalls = 0;

  @override
  Future<Result<List<WeekChampion>>> list({required int limit}) async {
    askedLimit = limit;
    return Result.ok(rows.take(limit).toList());
  }

  @override
  Future<Result<StoredAvatar?>> photo({
    required WeekWindow week,
    required UserId user,
  }) async {
    photoCalls++;
    photoWeek = week;
    photoUser = user;
    return Result.ok(stored);
  }

  @override
  Future<Result<WeekChampion?>> activeOf(WeekWindow week) async =>
      const Result.ok(null);

  @override
  Future<Result<List<WeekChampion>>> historyOf(WeekWindow week) async =>
      const Result.ok(<WeekChampion>[]);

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
}

final class _Podium implements WeekPodiumRepository {
  final List<WeekPodiumPlace> places = [];
  int? askedLimit;

  @override
  Future<Result<List<WeekPodiumPlace>>> list({required int limit}) async {
    askedLimit = limit;
    return Result.ok(places.take(limit).toList());
  }

  @override
  Future<Result<List<WeekPodiumPlace>>> of(WeekWindow week) async =>
      const Result.ok(<WeekPodiumPlace>[]);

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

WeekChampion _champion({required DateTime crownedAt}) => WeekChampion(
  week: _week,
  userId: const UserId(_u1),
  displayName: 'Ahmad',
  points: 21,
  exactCount: 3,
  decidedCount: 9,
  source: WeekCrownSource.owner,
  reason: 'level on every tie-break',
  crownedAt: crownedAt,
  crownedBy: const UserId(_owner),
);

void main() {
  group('ListWeekChampions', () {
    test('reads the standing champions with the one-year limit', () async {
      final repo = _Champions()
        ..rows.add(
          _champion(crownedAt: _week.endAt.add(const Duration(hours: 1))),
        );

      final result = await ListWeekChampions(champions: repo)(
        principal: _player,
      );

      final rows = (result as Ok<List<WeekChampion>>).value;
      expect(rows.single.userId.value, _u1);
      expect(repo.askedLimit, 52);
    });

    test('the celebration runs a day from the end of the week', () {
      final soon = _champion(
        crownedAt: _week.endAt.add(const Duration(hours: 1)),
      );
      // The owner crowned three days late: the celebration is still counted
      // from the week's end, like the month's.
      final tardy = _champion(
        crownedAt: _week.endAt.add(const Duration(days: 3)),
      );

      final expected = DateTime.utc(2026, 12, 7, 21);
      expect(ListWeekChampions.celebrateUntil(soon), expected);
      expect(ListWeekChampions.celebrateUntil(tardy), expected);
    });
  });

  group('ListWeekPodium', () {
    test('reads the standing places with two a week over a year', () async {
      final repo = _Podium()
        ..places.add(
          WeekPodiumPlace(
            week: _week,
            place: 2,
            userId: const UserId(_u2),
            displayName: 'Sara',
            points: 20,
            exactCount: 2,
            decidedCount: 9,
          ),
        );

      final result = await ListWeekPodium(podium: repo)(principal: _player);

      final rows = (result as Ok<List<WeekPodiumPlace>>).value;
      expect(rows.single.place, 2);
      expect(repo.askedLimit, 104);
    });
  });

  group('ReadWeekChampionPhoto', () {
    test('reads the picture of a player in a week', () async {
      final repo = _Champions()
        ..stored = StoredAvatar(
          bytes: const [137, 80, 78, 71],
          mime: 'image/png',
          updatedAt: DateTime.utc(2026, 12, 7),
        );

      final result = await ReadWeekChampionPhoto(champions: repo)(
        principal: _player,
        week: '2026-11-30',
        userId: _u1,
      );

      final photo = (result as Ok<StoredAvatar?>).value;
      expect(photo?.bytes, [137, 80, 78, 71]);
      expect(photo?.mime, 'image/png');
      expect(repo.photoWeek?.key, '2026-11-30');
      expect(repo.photoUser?.value, _u1);
    });

    test('no picture is Ok(null), not an error', () async {
      final repo = _Champions();

      final result = await ReadWeekChampionPhoto(champions: repo)(
        principal: _player,
        week: '2026-11-30',
        userId: _u1,
      );

      expect((result as Ok<StoredAvatar?>).value, isNull);
      expect(repo.photoCalls, 1);
    });

    test('a bad week or player is refused before the store is read', () async {
      final repo = _Champions();
      final useCase = ReadWeekChampionPhoto(champions: repo);

      expect(
        _codeOf(await useCase(principal: _player, week: 'soon', userId: _u1)),
        'week.start_malformed',
      );
      // A Tuesday is not a week's start.
      expect(
        _codeOf(
          await useCase(principal: _player, week: '2026-12-01', userId: _u1),
        ),
        'week.not_monday',
      );
      expect(
        await useCase(principal: _player, week: '2026-11-30', userId: 'x'),
        isA<Err<StoredAvatar?>>(),
      );
      expect(repo.photoCalls, 0);
    });
  });
}
