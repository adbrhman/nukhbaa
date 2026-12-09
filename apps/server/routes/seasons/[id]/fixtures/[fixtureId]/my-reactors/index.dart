import 'dart:io';

import 'package:application/application.dart';
import 'package:contracts/contracts.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:shared/shared.dart';

/// `GET /seasons/{id}/fixtures/{fixtureId}/my-reactors` -- the players who
/// reacted to the CALLER's own prediction for the fixture, newest first, with
/// the name each plays under and what they gave (migration 0094,
/// `ListMyPredictionReactors`).
///
/// The path has no "owner" segment on purpose: the list is always the
/// caller's, so no one can read another player's. Seen by whoever may see the
/// predictions: a member of the season, once the fixture has kicked off;
/// before that it is the same `409 prediction.fixture_not_started`.
///
/// The `/seasons` subtree is behind `bearerAuth`. `405` on any non-GET
/// method.
Future<Response> onRequest(
  RequestContext context,
  String id,
  String fixtureId,
) async {
  if (context.request.method != HttpMethod.get) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final principal = context.read<AuthenticatedUser>();

  final result = await root.listMyPredictionReactors(
    principal: principal,
    seasonId: id,
    fixtureId: fixtureId,
  );

  return switch (result) {
    Ok<List<PredictionReactorView>>(:final value) => Response.json(
      body: PredictionReactorsDto(
        reactors: [
          for (final reactor in value)
            PredictionReactorDto(
              participantId: reactor.participantId.value,
              displayName: reactor.displayName,
              kind: reactor.kind.wireValue,
              reactedAt: reactor.reactedAt,
            ),
        ],
      ).toJson(),
    ),
    Err<List<PredictionReactorView>>(:final error) => errorResponse(error),
  };
}
