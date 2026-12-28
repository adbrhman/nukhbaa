import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'fakes.dart';

const _league = 'a1000000-0000-0000-0000-0000000000f1';
const _fixture = 'f1000000-0000-0000-0000-000000000041';

final _kickoff = DateTime.utc(2026, 12, 20, 15);

final class _Corrections implements LiveScoreCorrections {
  final Map<String, LiveScoreCorrection> map = {};

  @override
  void set(String fixtureId, LiveScoreCorrection correction) =>
      map[fixtureId] = correction;

  @override
  void clear(String fixtureId) => map.remove(fixtureId);

  @override
  LiveScoreCorrection? of(String fixtureId) => map[fixtureId];
}

void main() {
  late FakeFootballDataProvider provider;
  late FakeProviderSyncStore store;
  late _Corrections corrections;
  late ResultExceptionBoard board;
  late SyncProviderResults sync;

  setUp(() {
    provider = FakeFootballDataProvider();
    store = FakeProviderSyncStore()
      ..pending = [
        PendingProviderFixture(
          fixtureId: _fixture,
          externalId: 'm1',
          kickoffAt: _kickoff,
          leagueId: _league,
        ),
      ];
    corrections = _Corrections();
    board = ResultExceptionBoard();
    sync = SyncProviderResults(
      providers: {'football-data': provider},
      store: store,
      leagueRepository: FakeLeagueRepository(const [
        League(
          id: LeagueRef(_league),
          name: 'Ligue 1',
          shortName: null,
          logoUrl: null,
        ),
      ]),
      rules: const [
        ProviderLeagueRule(
          source: 'football-data',
          externalLeagueId: 'FL1',
          leagueName: 'Ligue 1',
        ),
      ],
      recorder:
          ({
            required String fixtureId,
            required int homeGoals,
            required int awayGoals,
          }) async => const Result.ok(null),
      corrections: corrections,
      exceptions: board,
      confirmAfter: Duration.zero,
    );
  });

  void provides(ProviderMatchStatus status, {int? home, int? away}) {
    provider.answer('FL1', riyadhDayOf(_kickoff), [
      providerMatch(
        id: 'm1',
        league: 'FL1',
        home: 'a',
        away: 'b',
        kickoff: _kickoff,
        status: status,
        homeGoals: home,
        awayGoals: away,
      ),
    ]);
  }

  Future<void> runAt(Duration afterKickoff) async {
    final run = await sync(now: _kickoff.add(afterKickoff), apply: true);
    expect(run.isOk, isTrue);
  }

  List<ResultExceptionReason> reasons() => [
    for (final entry in board.all()) entry.reason,
  ];

  test('a postponed match is listed as postponed', () async {
    provides(ProviderMatchStatus.postponed);
    await runAt(const Duration(hours: 2));
    expect(reasons(), [ResultExceptionReason.postponed]);
  });

  test('a late match is listed until its result is recorded', () async {
    provides(ProviderMatchStatus.live);
    await runAt(const Duration(hours: 2));
    expect(reasons(), isEmpty);
    await runAt(const Duration(hours: 7));
    expect(reasons(), [ResultExceptionReason.overdue]);
    provides(ProviderMatchStatus.finished, home: 1, away: 0);
    await runAt(const Duration(hours: 9));
    expect(reasons(), isEmpty);
  });

  test('a result an admin enters clears the entry', () async {
    provides(ProviderMatchStatus.postponed);
    await runAt(const Duration(hours: 2));
    store.pending = const [];
    await runAt(const Duration(hours: 3));
    expect(reasons(), isEmpty);
  });

  test('an entry outlives the window the sync asks about', () async {
    provides(ProviderMatchStatus.postponed);
    await runAt(const Duration(hours: 2));
    await runAt(const Duration(hours: 25));
    expect(reasons(), [ResultExceptionReason.postponed]);
    await runAt(const Duration(days: 32));
    expect(reasons(), isEmpty);
  });

  test('a score against an admin correction is listed', () async {
    corrections.set(
      _fixture,
      LiveScoreCorrection(
        homeGoals: 2,
        awayGoals: 1,
        baseHomeGoals: 2,
        baseAwayGoals: 2,
        setAt: _kickoff,
      ),
    );
    provides(ProviderMatchStatus.finished, home: 3, away: 2);
    await runAt(const Duration(hours: 2));
    expect(reasons(), [ResultExceptionReason.correctionUnsettled]);
  });
}
