import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// hard03b: the admins' corrections of running scores are kept in the
// journal (football_data.live_score_corrections, migration 0232) beside the
// in-memory store, and loaded back when the server starts.
const _fixture = 'f1000000-0000-0000-0000-000000000018';
const _other = 'f1000000-0000-0000-0000-000000000019';

const _admin = AuthenticatedUser(
  userId: UserId('5e5e5e5e-0000-4000-8000-0000000001c1'),
  role: PlatformRole.admin,
);

final _now = DateTime.utc(2026, 10, 18, 16, 2);

/// Lets the journal writes the use-case left running in the background end.
Future<void> _settle() => Future<void>.delayed(Duration.zero);

final class _Board implements LiveScoreBoard {
  final Map<String, LiveScore> scores = {};

  @override
  void put(Map<String, LiveScore> s) => scores.addAll(s);

  @override
  void remove(Iterable<String> ids) => ids.forEach(scores.remove);

  @override
  Map<String, LiveScore> read(Iterable<String> ids) => {
    for (final id in ids)
      if (scores[id] != null) id: scores[id]!,
  };
}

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

final class _Clock implements Clock {
  @override
  DateTime nowUtc() => _now;
}

final class _Journal implements LiveScoreCorrectionJournal {
  final List<({String fixtureId, UserId actor, LiveScoreCorrection what})>
  sets = [];
  final List<({String fixtureId, UserId actor, DateTime at})> clears = [];
  Result<void> answer = const Result.ok(null);
  bool throwing = false;
  Result<Map<String, LiveScoreCorrection>> standingAnswer = const Result.ok({});
  DateTime? askedSince;

  Future<Result<void>> _reply() => throwing
      ? Future<Result<void>>.error(StateError('boom'))
      : Future<Result<void>>.value(answer);

  @override
  Future<Result<void>> recordSet({
    required String fixtureId,
    required UserId actor,
    required LiveScoreCorrection correction,
  }) {
    sets.add((fixtureId: fixtureId, actor: actor, what: correction));
    return _reply();
  }

  @override
  Future<Result<void>> recordClear({
    required String fixtureId,
    required UserId actor,
    required DateTime at,
  }) {
    clears.add((fixtureId: fixtureId, actor: actor, at: at));
    return _reply();
  }

  @override
  Future<Result<Map<String, LiveScoreCorrection>>> standing({
    required DateTime since,
  }) async {
    askedSince = since;
    return standingAnswer;
  }
}

void main() {
  late _Board board;
  late _Corrections corrections;
  late _Journal journal;
  late List<AppError> reported;
  late AdminCorrectLiveScore correct;

  setUp(() {
    board = _Board()
      ..scores[_fixture] = LiveScore(
        homeGoals: 2,
        awayGoals: 2,
        finished: false,
        updatedAt: _now,
        minute: 62,
      );
    corrections = _Corrections();
    journal = _Journal();
    reported = <AppError>[];
    correct = AdminCorrectLiveScore(
      providerScores: board,
      corrections: corrections,
      clock: _Clock(),
      journal: journal,
      onJournalError: reported.add,
    );
  });

  Result<LiveScoreCorrection> makeIt() => correct(
    principal: _admin,
    fixtureId: _fixture,
    homeGoals: 2,
    awayGoals: 1,
  );

  group('AdminCorrectLiveScore with a journal', () {
    test('a correction is kept with the admin who made it and the '
        'provider figure it was made against', () async {
      expect(makeIt().isOk, isTrue);
      await _settle();

      final kept = journal.sets.single;
      expect(kept.fixtureId, _fixture);
      expect(kept.actor.value, _admin.userId.value);
      expect(
        (
          kept.what.homeGoals,
          kept.what.awayGoals,
          kept.what.baseHomeGoals,
          kept.what.baseAwayGoals,
          kept.what.setAt,
        ),
        (2, 1, 2, 2, _now),
      );
      expect(corrections.of(_fixture), same(kept.what));
      expect(reported, isEmpty);
    });

    test('a refused correction is not kept', () async {
      final refused = correct(
        principal: _admin,
        fixtureId: _other,
        homeGoals: 1,
        awayGoals: 0,
      );
      await _settle();

      expect(refused.isErr, isTrue);
      expect(journal.sets, isEmpty);
    });

    test('taking a correction back is kept, and only when one stood', () async {
      correct.clear(principal: _admin, fixtureId: _fixture);
      await _settle();
      expect(journal.clears, isEmpty);

      makeIt();
      final cleared = correct.clear(principal: _admin, fixtureId: _fixture);
      await _settle();

      expect(cleared.isOk, isTrue);
      expect(corrections.of(_fixture), isNull);
      final kept = journal.clears.single;
      expect(
        (kept.fixtureId, kept.actor.value, kept.at),
        (_fixture, _admin.userId.value, _now),
      );
    });

    test('a journal that answers with an error does not fail the '
        'correction, and the error is reported', () async {
      journal.answer = const Result.err(
        AppError.transient('db.unreachable', 'no connection'),
      );

      final made = makeIt();
      await _settle();

      expect(made.isOk, isTrue);
      expect(corrections.of(_fixture), isNotNull);
      expect(reported.single.code, 'db.unreachable');
    });

    test('a journal that throws is reported too', () async {
      journal.throwing = true;

      final made = makeIt();
      await _settle();

      expect(made.isOk, isTrue);
      expect(corrections.of(_fixture), isNotNull);
      expect(reported.single.code, 'football_data.correction_journal_failed');
    });

    test('without a journal nothing changes', () async {
      final plain = AdminCorrectLiveScore(
        providerScores: board,
        corrections: corrections,
        clock: _Clock(),
      );

      final made = plain(
        principal: _admin,
        fixtureId: _fixture,
        homeGoals: 2,
        awayGoals: 1,
      );

      expect(made.isOk, isTrue);
      expect(corrections.of(_fixture), isNotNull);
      expect(journal.sets, isEmpty);
    });
  });

  group('RestoreLiveScoreCorrections', () {
    final standing = LiveScoreCorrection(
      homeGoals: 2,
      awayGoals: 1,
      baseHomeGoals: 2,
      baseAwayGoals: 2,
      setAt: _now.subtract(const Duration(hours: 3)),
    );

    test('puts the standing corrections back in the store, asking only for '
        'those within the span the store keeps', () async {
      journal.standingAnswer = Result.ok({_fixture: standing});
      final restore = RestoreLiveScoreCorrections(
        journal: journal,
        corrections: corrections,
        clock: _Clock(),
      );

      final restored = await restore();

      expect((restored as Ok<int>).value, 1);
      expect(corrections.of(_fixture), same(standing));
      expect(journal.askedSince, _now.subtract(const Duration(hours: 30)));
    });

    test('a journal that cannot be read leaves the store as it was and '
        'returns the error', () async {
      journal.standingAnswer = const Result.err(
        AppError.transient('db.unreachable', 'no connection'),
      );
      final restore = RestoreLiveScoreCorrections(
        journal: journal,
        corrections: corrections,
        clock: _Clock(),
      );

      final restored = await restore();

      expect(restored.isErr, isTrue);
      expect(corrections.map, isEmpty);
    });
  });
}
