// NK418c1_03
import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/week_dto_mapper.dart';
import 'package:shared/shared.dart';

/// `GET /weeks` -- every crowned week, newest first, with the podium of
/// those weeks beside it (script 418c). Each row carries the moment its
/// celebration ends (`celebrate_until`, a day after the week's end), the
/// celebration picture and the champion's own avatar when there are any.
/// Any signed-in player; any other method is `405`; `503
/// weeks.unavailable` where the use case is not wired.
Future<Response> onRequest(RequestContext context) async {
  if (context.request.method != HttpMethod.get) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final listChampions = root.listWeekChampions;
  if (listChampions == null) {
    return errorResponse(
      const AppError.transient(
        'weeks.unavailable',
        'The weekly contest is unavailable',
      ),
    );
  }
  final principal = context.read<AuthenticatedUser>();

  final result = await listChampions(principal: principal);
  if (result is Err<List<WeekChampion>>) {
    return errorResponse(result.error);
  }
  // The podium is decoration beside the champions: a failed read leaves it
  // out rather than failing the champions.
  final listPodium = root.listWeekPodium;
  final List<WeekPodiumPlace> podium = listPodium == null
      ? const <WeekPodiumPlace>[]
      : switch (await listPodium(principal: principal)) {
          Ok<List<WeekPodiumPlace>>(:final value) => value,
          Err<List<WeekPodiumPlace>>() => const <WeekPodiumPlace>[],
        };
  return Response.json(
    body: weekChampionsToDto(
      (result as Ok<List<WeekChampion>>).value,
      podium: podium,
    ).toJson(),
  );
}
