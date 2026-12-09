import 'package:api_client/src/api_transport.dart';
import 'package:contracts/contracts.dart';
import 'package:shared/shared.dart';

/// Typed client for the Prediction surface of `apps/server`.
///
/// Wraps exactly the prediction routes that exist today, verbatim:
///   * `POST /seasons/{id}/fixtures/{fixtureId}/prediction` (submit/amend a
///     single fixture) -> [FixturePredictionDto] (Axiom 4 Amendment; the
///     per-fixture sibling of the retired round-based submission — the body is
///     [FixturePredictionCommandDto]: predicted scoreline + optional
///     `is_double`; the participant is resolved server-side, never sent by
///     the client).
///   * `GET /me/fixture-predictions` (own aggregated fixture-prediction
///     history, every fixture + season) -> `List<FixturePredictionDto>`
///     (`routes/me/fixture-predictions.dart`). Always the caller's own
///     predictions; a
///     caller who has never predicted a fixture gets a legitimate empty
///     array.
///
/// Every route is behind `bearerAuth`. Every method returns a
/// typed [Result] and never throws. This is the ONLY prediction write path a
/// client has — there is no direct Supabase write (ADR-002 §2.2/§2.8): every
/// submission goes through the server use-case API here.
final class PredictionApi {
  /// Creates the Prediction client over the shared [ApiTransport].
  const PredictionApi(this._transport);

  final ApiTransport _transport;

  /// `POST /seasons/{id}/fixtures/{fixtureId}/prediction` — submit or
  /// idempotently amend the caller's prediction for a single [fixtureId]
  /// within season [seasonId] (Axiom 4 Amendment; the per-fixture sibling of
  /// the retired round-based `submitPrediction`).
  ///
  /// [isDouble] defaults to `false`, matching the server's optional-field
  /// default. Returns the stored [FixturePredictionDto] on `200`. Business
  /// failures surface with their stable codes, e.g.:
  ///   * malformed body                     -> `Err(validation)` (`400`);
  ///   * fixture locked / daily-double cap   -> `Err(invariant)` (`409`).
  Future<Result<FixturePredictionDto>> submitFixturePrediction({
    required String seasonId,
    required String fixtureId,
    required int homeGoals,
    required int awayGoals,
    bool isDouble = false,
  }) {
    final command = FixturePredictionCommandDto(
      homeGoals: homeGoals,
      awayGoals: awayGoals,
      isDouble: isDouble,
    );
    return _transport.postObject<FixturePredictionDto>(
      '/seasons/$seasonId/fixtures/$fixtureId/prediction',
      body: command.toJson(),
      parse: FixturePredictionDto.fromJson,
    );
  }

  /// `GET /seasons/{id}/fixtures/{fixtureId}/prediction-distribution` —
  /// server-aggregated home/away win shares for the fixture card. Individual
  /// predictions never cross this API boundary.
  Future<Result<FixturePredictionDistributionDto>>
  getFixturePredictionDistribution({
    required String seasonId,
    required String fixtureId,
  }) {
    return _transport.getObject<FixturePredictionDistributionDto>(
      '/seasons/$seasonId/fixtures/$fixtureId/prediction-distribution',
      parse: FixturePredictionDistributionDto.fromJson,
    );
  }

  /// `GET /seasons/{id}/fixtures/{fixtureId}/predictions` -- every member's
  /// prediction for [fixtureId], each carrying its player's name, available
  /// only once the fixture has kicked off. Before kickoff the server refuses
  /// `409 prediction.fixture_not_started`; a started fixture nobody predicted
  /// is a legitimate empty list.
  Future<Result<List<FixturePredictionDto>>> listFixturePredictions({
    required String seasonId,
    required String fixtureId,
  }) {
    return _transport.getList<FixturePredictionDto>(
      '/seasons/$seasonId/fixtures/$fixtureId/predictions',
      parseElement: FixturePredictionDto.fromJson,
    );
  }

  /// `GET /seasons/{id}/predictions-board?fixtures=a,b` -- the players'
  /// predictions board of a day in one read (2026-10-11): for each of
  /// [fixtureIds] (1..40, started ones) everyone's predictions, the
  /// scores and the reactions, behind the same kickoff gate as
  /// [listFixturePredictions]. A refused fixture is a column with its
  /// `error_code`; only a failure of the whole read is an `Err`.
  Future<Result<PredictionsBoardDto>> predictionsBoard({
    required String seasonId,
    required List<String> fixtureIds,
  }) {
    return _transport.getObject<PredictionsBoardDto>(
      '/seasons/$seasonId/predictions-board',
      query: <String, String>{'fixtures': fixtureIds.join(',')},
      parse: PredictionsBoardDto.fromJson,
    );
  }

  /// `GET /seasons/{id}/fixtures/{fixtureId}/reactions` -- the reactions
  /// every prediction for [fixtureId] received, with the caller's own
  /// (migration 0094). The same kickoff gate as the predictions.
  Future<Result<PredictionReactionsDto>> listPredictionReactions({
    required String seasonId,
    required String fixtureId,
  }) {
    return _transport.getObject<PredictionReactionsDto>(
      '/seasons/$seasonId/fixtures/$fixtureId/reactions',
      parse: PredictionReactionsDto.fromJson,
    );
  }

  /// `GET /seasons/{id}/fixtures/{fixtureId}/my-reactors` -- the players who
  /// reacted to the CALLER's own prediction for [fixtureId], newest first,
  /// with the name each plays under (migration 0094). There is no owner
  /// segment: the list is always the caller's. The same kickoff gate as the
  /// predictions.
  Future<Result<PredictionReactorsDto>> listMyPredictionReactors({
    required String seasonId,
    required String fixtureId,
  }) {
    return _transport.getObject<PredictionReactorsDto>(
      '/seasons/$seasonId/fixtures/$fixtureId/my-reactors',
      parse: PredictionReactorsDto.fromJson,
    );
  }

  /// `PUT /seasons/{id}/fixtures/{fixtureId}/predictions/{participantId}/
  /// reaction` -- reacts with [kind] (one of [predictionReactionKinds]) to
  /// that player's prediction, or changes the caller's reaction to it.
  Future<Result<bool>> reactToPrediction({
    required String seasonId,
    required String fixtureId,
    required String participantId,
    required String kind,
  }) {
    return _transport.putObject<bool>(
      '/seasons/$seasonId/fixtures/$fixtureId/predictions/$participantId/'
      'reaction',
      body: <String, Object?>{'emoji': kind},
      parse: (json) => json['reacted'] == true,
    );
  }

  /// `DELETE` of the same path -- takes the caller's reaction back; false
  /// when there was none.
  Future<Result<bool>> removePredictionReaction({
    required String seasonId,
    required String fixtureId,
    required String participantId,
  }) {
    return _transport.deleteObject<bool>(
      '/seasons/$seasonId/fixtures/$fixtureId/predictions/$participantId/'
      'reaction',
      parse: (json) => json['removed'] == true,
    );
  }

  /// `GET /me/fixture-predictions` — the caller's own aggregated
  /// fixture-prediction history: every per-fixture prediction they have ever
  /// submitted, across every fixture and every season (Axiom 4 Amendment; the
  /// per-fixture sibling of the retired `myPredictions` round-level
  /// endpoint), newest submission first.
  ///
  /// An empty list means the caller has never submitted a fixture prediction
  /// — a legitimate result, never an error.
  Future<Result<List<FixturePredictionDto>>> myFixturePredictions() {
    return _transport.getList<FixturePredictionDto>(
      '/me/fixture-predictions',
      parseElement: FixturePredictionDto.fromJson,
    );
  }
}
