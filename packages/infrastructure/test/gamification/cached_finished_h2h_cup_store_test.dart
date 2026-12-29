import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/infrastructure.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

const _title = H2hCupTitle(
  place: 1,
  champion: null,
  runnerUp: null,
  how: 'vacant',
);

H2hCupState _state(int titles) => H2hCupState(
  entries: const [],
  stages: const [],
  titles: List<H2hCupTitle>.filled(titles, _title),
);

final class _Cups implements H2hCupStore {
  final List<DateTime> asked = [];
  int titles = 0;

  @override
  Future<Result<H2hCupState>> stateOf(DateTime monthStart) async {
    asked.add(monthStart);
    return Result.ok(_state(titles));
  }

  @override
  Future<Result<void>> crown({
    required DateTime monthStart,
    required int place,
    required UserId? champion,
    required UserId? runnerUp,
    required String how,
  }) async {
    titles++;
    return const Result.ok(null);
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final november = DateTime.utc(2026, 11);
  final december = DateTime.utc(2026, 12);

  test('a finished cup is read once until the hold ends', () async {
    final inner = _Cups()..titles = 3;
    var now = DateTime.utc(2026, 12, 29);
    final cups = CachedFinishedH2hCupStore(inner, now: () => now);

    await cups.stateOf(november);
    final again = await cups.stateOf(november);
    expect(inner.asked, hasLength(1));
    expect((again as Ok<H2hCupState>).value.titles, hasLength(3));

    now = now.add(const Duration(hours: 6));
    await cups.stateOf(november);
    expect(inner.asked, hasLength(2));

    cups.forget();
    await cups.stateOf(november);
    expect(inner.asked, hasLength(3));
  });

  test('a cup still playing is read every time', () async {
    final inner = _Cups()..titles = 2;
    final cups = CachedFinishedH2hCupStore(inner);

    await cups.stateOf(november);
    await cups.stateOf(november);
    expect(inner.asked, hasLength(2));
  });

  test('a bracket month is finished with its one title', () async {
    final inner = _Cups();
    final cups = CachedFinishedH2hCupStore(inner);

    await cups.stateOf(december);
    await cups.crown(
      monthStart: december,
      place: 1,
      champion: null,
      runnerUp: null,
      how: 'vacant',
    );
    await cups.stateOf(december);
    await cups.stateOf(december);
    expect(inner.asked, hasLength(2));
  });
}
