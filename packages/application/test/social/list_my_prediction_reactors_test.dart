import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../competition/fake_competition_repository.dart';
import '../competition/fakes.dart' show FixedClock, userPrincipal;
import '../ledger/fakes.dart' show FakeParticipantReader;
import '../prediction/fake_fixture_prediction_repository.dart';
import '../prediction/fake_fixture_schedule_repository.dart';
import '../scoring/fakes.dart' show scoringParticipant;

const _season = '11111111-1111-1111-1111-111111111111';
const _fixture = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
const _meUser = '22222222-2222-2222-2222-222222222222';
const _outsiderUser = '33333333-3333-3333-3333-333333333333';
const _meParticipant = '44444444-4444-4444-4444-444444444444';
const _aParticipant = '55555555-5555-5555-5555-555555555555';
const _aUser = '66666666-6666-6666-6666-666666666666';
const _bParticipant = '77777777-7777-7777-7777-777777777777';
const _bUser = '88888888-8888-8888-8888-888888888888';

/// A participant the name reader does not know.
const _namelessParticipant = '99999999-9999-9999-9999-999999999999';

final DateTime _kickoff = DateTime.utc(2026, 10, 6, 18);

FixtureRef _ref() => (FixtureRef.tryParse(_fixture) as Ok<FixtureRef>).value;

PredictionReactor _row(String participant, ReactionKind kind, DateTime at) =>
    PredictionReactor(
      participantId: ParticipantId(participant),
      kind: kind,
      reactedAt: at,
    );

/// What the store holds, and what the use-case asked it for.
final class _Reactors implements PredictionReactionRepository {
  _Reactors(this.rows, {this.fails = false});

  final List<PredictionReactor> rows;
  final bool fails;

  ParticipantId? lastTarget;
  int? lastLimit;

  @override
  Future<Result<List<PredictionReactor>>> reactors({
    required SeasonId seasonId,
    required FixtureRef fixture,
    required ParticipantId target,
    required int limit,
  }) async {
    lastTarget = target;
    lastLimit = limit;
    if (fails) {
      return const Result.err(AppError.transient('db.down', 'down'));
    }
    return Result.ok(rows);
  }

  @override
  Future<Result<PredictionReactionWrite>> upsert({
    required String id,
    required SeasonId seasonId,
    required FixtureRef fixture,
    required ParticipantId target,
    required UserId reactor,
    required ReactionKind kind,
    required DateTime reactedAt,
  }) => throw StateError('the reactors read never writes');

  @override
  Future<Result<bool>> remove({
    required FixtureRef fixture,
    required ParticipantId target,
    required UserId reactor,
  }) => throw StateError('the reactors read never writes');

  @override
  Future<Result<List<PredictionReactionTally>>> tallies({
    required SeasonId seasonId,
    required FixtureRef fixture,
    required UserId viewer,
  }) => throw StateError('the reactors read never counts');
}

/// The participants off every board, as [OffBoardParticipants] reads them.
final class _OffBoard implements OffBoardParticipants {
  _OffBoard(this.ids, {this.fails = false});

  final Set<String> ids;
  final bool fails;

  @override
  Future<Result<Set<ParticipantId>>> all() async => fails
      ? const Result.err(AppError.transient('db.down', 'down'))
      : Result.ok({for (final id in ids) ParticipantId(id)});
}

typedef _Harness = ({ListMyPredictionReactors list, _Reactors store});

_Harness _harness({
  required DateTime now,
  List<PredictionReactor> rows = const <PredictionReactor>[],
  Set<String> offBoard = const <String>{},
  bool storeDown = false,
  bool offBoardDown = false,
}) {
  final competition = FakeCompetitionRepository();
  final predictions = FakeFixturePredictionRepository();
  final schedules = FakeFixtureScheduleRepository();
  final names = FakeParticipantReader();
  final me = scoringParticipant(
    id: _meParticipant,
    seasonId: _season,
    userId: _meUser,
  );
  competition.seedParticipant(me);
  names
    ..seed(me)
    ..seed(
      scoringParticipant(id: _aParticipant, seasonId: _season, userId: _aUser),
    )
    ..seed(
      scoringParticipant(id: _bParticipant, seasonId: _season, userId: _bUser),
    );
  predictions
    ..seedSeasonFixture(
      (SeasonFixture.create(
                seasonId: (SeasonId.tryParse(_season) as Ok<SeasonId>).value,
                fixture: _ref(),
                displayOrder: 0,
              )
              as Ok<SeasonFixture>)
          .value,
    )
    ..seedPrediction(
      FixturePrediction.fromStored(
        id: (PredictionId.tryParse(_meParticipant) as Ok<PredictionId>).value,
        fixture: _ref(),
        participantId: const ParticipantId(_meParticipant),
        homeGoals: 2,
        awayGoals: 1,
      ),
      DateTime.utc(2026, 10, 6, 12),
    );
  schedules.seed(
    FixtureSchedule.fromStored(
      fixture: _ref(),
      homeTeam: 'Arsenal',
      awayTeam: 'Chelsea',
      kickoffAt: _kickoff,
    ),
  );
  final reveal = ListFixturePredictions(
    competitionRepository: competition,
    fixturePredictionRepository: predictions,
    fixtureScheduleRepository: schedules,
    participantReader: names,
    clock: FixedClock(now),
  );
  final store = _Reactors(rows, fails: storeDown);
  return (
    list: ListMyPredictionReactors(
      reveal: reveal,
      competition: competition,
      reactions: store,
      participants: names,
      offBoard: _OffBoard(offBoard, fails: offBoardDown),
    ),
    store: store,
  );
}

Future<Result<List<PredictionReactorView>>> _call(
  _Harness h, {
  String user = _meUser,
}) => h.list(
  principal: userPrincipal(user),
  seasonId: _season,
  fixtureId: _fixture,
);

void main() {
  final after = _kickoff.add(const Duration(minutes: 10));

  test(
    'the caller sees who reacted to their own prediction, newest first',
    () async {
      final h = _harness(
        now: after,
        rows: [
          _row(
            _bParticipant,
            ReactionKind.clap,
            DateTime.utc(2026, 10, 6, 19, 30),
          ),
          _row(_aParticipant, ReactionKind.fire, DateTime.utc(2026, 10, 6, 19)),
        ],
      );

      final result = await _call(h);

      final views = (result as Ok<List<PredictionReactorView>>).value;
      expect(
        [for (final v in views) v.participantId.value],
        [_bParticipant, _aParticipant],
      );
      expect(views.first.kind, ReactionKind.clap);
      expect(views.first.displayName, 'Test User');
      expect(views.first.reactedAt, DateTime.utc(2026, 10, 6, 19, 30));
      expect(views.last.kind, ReactionKind.fire);
    },
  );

  test('only the caller own prediction is ever read', () async {
    final h = _harness(now: after);

    await _call(h);

    expect(h.store.lastTarget, const ParticipantId(_meParticipant));
  });

  test('nobody reacting is an empty list, not an error', () async {
    final h = _harness(now: after);

    final result = await _call(h);

    expect((result as Ok<List<PredictionReactorView>>).value, isEmpty);
  });

  test('a suspended or hidden player is left out', () async {
    final h = _harness(
      now: after,
      rows: [
        _row(
          _bParticipant,
          ReactionKind.clap,
          DateTime.utc(2026, 10, 6, 19, 30),
        ),
        _row(_aParticipant, ReactionKind.fire, DateTime.utc(2026, 10, 6, 19)),
      ],
      offBoard: {_bParticipant},
    );

    final result = await _call(h);

    final views = (result as Ok<List<PredictionReactorView>>).value;
    expect([for (final v in views) v.participantId.value], [_aParticipant]);
  });

  test('a player without a name is listed with an empty one', () async {
    final h = _harness(
      now: after,
      rows: [
        _row(
          _namelessParticipant,
          ReactionKind.like,
          DateTime.utc(2026, 10, 6, 19),
        ),
      ],
    );

    final result = await _call(h);

    final view = (result as Ok<List<PredictionReactorView>>).value.single;
    expect(view.displayName, isEmpty);
    expect(view.kind, ReactionKind.like);
  });

  test('at most maxShown players come back, the newest ones', () async {
    final h = _harness(
      now: after,
      rows: [
        for (var i = 0; i < ListMyPredictionReactors.maxShown + 5; i++)
          _row(
            _aParticipant,
            ReactionKind.fire,
            DateTime.utc(2026, 10, 7).subtract(Duration(minutes: i)),
          ),
      ],
    );

    final result = await _call(h);

    final views = (result as Ok<List<PredictionReactorView>>).value;
    expect(views, hasLength(ListMyPredictionReactors.maxShown));
    expect(views.first.reactedAt, DateTime.utc(2026, 10, 7));
    expect(h.store.lastLimit, greaterThan(ListMyPredictionReactors.maxShown));
  });

  test('before kickoff nothing is listed', () async {
    final h = _harness(now: _kickoff.subtract(const Duration(minutes: 1)));

    final result = await _call(h);

    expect(
      (result as Err<List<PredictionReactorView>>).error.code,
      'prediction.fixture_not_started',
    );
    expect(h.store.lastTarget, isNull);
  });

  test('only a member of the season reads the list', () async {
    final h = _harness(now: after);

    final result = await _call(h, user: _outsiderUser);

    expect(
      (result as Err<List<PredictionReactorView>>).error.code,
      'prediction.not_a_participant',
    );
    expect(h.store.lastTarget, isNull);
  });

  test('a store that is down is passed through', () async {
    final h = _harness(now: after, storeDown: true);

    final result = await _call(h);

    expect((result as Err<List<PredictionReactorView>>).error.code, 'db.down');
  });

  test('an off-board read that is down is passed through', () async {
    final h = _harness(
      now: after,
      rows: [
        _row(_aParticipant, ReactionKind.fire, DateTime.utc(2026, 10, 6, 19)),
      ],
      offBoardDown: true,
    );

    final result = await _call(h);

    expect((result as Err<List<PredictionReactorView>>).error.code, 'db.down');
  });
}
