import 'package:application/src/competition/ports/competition_repository.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:application/src/ledger/ports/participant_reader.dart';
import 'package:application/src/prediction/list_fixture_predictions.dart';
import 'package:application/src/prediction/ports/off_board_participants.dart';
import 'package:application/src/social/ports/prediction_reaction_repository.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// One player who reacted to the caller's prediction, with the name they play
/// under.
final class PredictionReactorView {
  /// Creates the view of one reacting player.
  const PredictionReactorView({
    required this.participantId,
    required this.displayName,
    required this.kind,
    required this.reactedAt,
  });

  /// The reacting player, as a participant of the season.
  final ParticipantId participantId;

  /// The name they play under; empty when they have none.
  final String displayName;

  /// What they gave.
  final ReactionKind kind;

  /// When they gave it, in UTC.
  final DateTime reactedAt;
}

/// Query use-case: who reacted to the caller's OWN prediction for one fixture
/// (migration 0094), newest first -- the names behind the counts the
/// predictions board shows.
///
/// There is no "owner" input: the prediction read is always the caller's, so
/// nobody can ask for another player's list (decision d1 of
/// `docs/handoff/prediction-reactors-plan.md`).
///
/// The gate is the predictions' own ([ListFixturePredictions] -- a member of
/// the season, once the fixture has kicked off); its refusals pass through
/// unchanged. A suspended or hidden player ([OffBoardParticipants]) is left
/// out, as on every board, and at most [maxShown] players are returned.
///
/// Never throws; returns a typed [Result].
final class ListMyPredictionReactors {
  /// Creates the use-case over its collaborators.
  const ListMyPredictionReactors({
    required ListFixturePredictions reveal,
    required CompetitionRepository competition,
    required PredictionReactionRepository reactions,
    required ParticipantReader participants,
    OffBoardParticipants? offBoard,
  }) : _reveal = reveal,
       _competition = competition,
       _reactions = reactions,
       _participants = participants,
       _offBoard = offBoard;

  final ListFixturePredictions _reveal;
  final CompetitionRepository _competition;
  final PredictionReactionRepository _reactions;
  final ParticipantReader _participants;

  /// The suspended and hidden participants; null keeps them.
  final OffBoardParticipants? _offBoard;

  /// The most players one call returns.
  static const int maxShown = 100;

  /// How many rows are read before the off-board players are dropped, so that
  /// dropping a few still leaves [maxShown] to show.
  static const int _readLimit = 400;

  /// The players who reacted to [principal]'s prediction for [fixtureId] in
  /// [seasonId], newest first.
  Future<Result<List<PredictionReactorView>>> call({
    required AuthenticatedUser principal,
    required String seasonId,
    required String fixtureId,
  }) async {
    final auth = Authorization.requireRole(principal, PlatformRole.user);
    if (auth is Err<AuthenticatedUser>) {
      return Result.err(auth.error);
    }
    final gate = await _reveal(
      principal: principal,
      seasonId: seasonId,
      fixtureId: fixtureId,
    );
    if (gate is Err<FixturePredictionReveal>) {
      return Result.err(gate.error);
    }
    // The reveal parsed both ids before it let the caller through.
    final season = (SeasonId.tryParse(seasonId) as Ok<SeasonId>).value;
    final fixture = (FixtureRef.tryParse(fixtureId) as Ok<FixtureRef>).value;

    final ownerResult = await _competition.findParticipant(
      season,
      principal.userId,
    );
    if (ownerResult is Err<Participant?>) {
      return Result.err(ownerResult.error);
    }
    final owner = (ownerResult as Ok<Participant?>).value;
    if (owner == null) {
      return const Result.err(
        AppError.authorization(
          'prediction.not_a_participant',
          'Only a member of the season may view its predictions',
        ),
      );
    }

    final readResult = await _reactions.reactors(
      seasonId: season,
      fixture: fixture,
      target: owner.id,
      limit: _readLimit,
    );
    if (readResult is Err<List<PredictionReactor>>) {
      return Result.err(readResult.error);
    }
    var reactors = (readResult as Ok<List<PredictionReactor>>).value;

    final offBoard = _offBoard;
    if (offBoard != null && reactors.isNotEmpty) {
      final away = await offBoard.all();
      if (away is Err<Set<ParticipantId>>) {
        return Result.err(away.error);
      }
      final off = (away as Ok<Set<ParticipantId>>).value;
      if (off.isNotEmpty) {
        reactors = <PredictionReactor>[
          for (final reactor in reactors)
            if (!off.contains(reactor.participantId)) reactor,
        ];
      }
    }
    if (reactors.length > maxShown) {
      reactors = reactors.sublist(0, maxShown);
    }
    if (reactors.isEmpty) {
      return const Result.ok(<PredictionReactorView>[]);
    }

    final namesResult = await _participants.findDisplayNames(<ParticipantId>[
      for (final reactor in reactors) reactor.participantId,
    ]);
    if (namesResult is Err<Map<String, String>>) {
      return Result.err(namesResult.error);
    }
    final names = (namesResult as Ok<Map<String, String>>).value;
    return Result.ok(<PredictionReactorView>[
      for (final reactor in reactors)
        PredictionReactorView(
          participantId: reactor.participantId,
          displayName: names[reactor.participantId.value] ?? '',
          kind: reactor.kind,
          reactedAt: reactor.reactedAt,
        ),
    ]);
  }
}
