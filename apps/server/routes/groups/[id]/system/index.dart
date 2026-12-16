import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/group_dto_mapper.dart';
import 'package:server/http/json_body.dart';
import 'package:shared/shared.dart';

// NKsqd10e
/// PATCH /groups/{id}/system - change the system a group competes in
/// (sqd10, docs/handoff/group-system-change-plan.md).
///
/// **Owner-only** (Groups decision #2): the gate is the per-group
/// [GroupRole], enforced entirely inside `ChangeGroupSystem` - a non-owner
/// member is refused `401` `group.not_owner`, a non-member `401`
/// `group.not_a_member` (no existence oracle - decision #3). The rules of
/// the move itself live in the use-case/domain, never here: an unknown
/// system token is `400` `group.system_unknown`, leaving `duels` is `409`
/// `group.system_locked`, and moving to it with fewer than six members is
/// `409` `group.duels_needs_six`. A move to `duels` records `duelsSince`,
/// so the duels start from the next Riyadh day and no past day is settled.
///
/// Body: `{ "system": "monthly" | "weekly" | "daily" | "duels" }`. Returns
/// the updated [GroupDto] with the real `member_count` - the caller is the
/// owner, hence a member - mirroring the rename/rotate routes. `405` on any
/// non-PATCH method.
Future<Response> onRequest(RequestContext context, String id) async {
  if (context.request.method != HttpMethod.patch) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final principal = context.read<AuthenticatedUser>();

  final bodyResult = await readJsonObject(context.request);
  if (bodyResult is Err<Map<String, Object?>>) {
    return errorResponse(bodyResult.error);
  }
  final body = (bodyResult as Ok<Map<String, Object?>>).value;

  final system = requireString(body, 'system');
  if (system is Err<String>) {
    return errorResponse(system.error);
  }

  final result = await root.changeGroupSystem(
    principal: principal,
    groupId: id,
    system: (system as Ok<String>).value,
  );

  return switch (result) {
    Ok<Group>() => _reReadForCount(root, principal, id, result),
    Err<Group>(:final error) => errorResponse(error),
  };
}

/// After a successful change, shape the response with the group's real
/// member count via the member-gated read (the caller proved to be the
/// owner, hence a member), falling back to the changed group with a minimum
/// count of 1 on the unlikely event of a concurrent deletion - the change
/// itself is still reported, exactly as the rename and rotate routes do.
Future<Response> _reReadForCount(
  CompositionRoot root,
  AuthenticatedUser principal,
  String id,
  Ok<Group> changed,
) async {
  final read = await root.getGroup(principal: principal, groupId: id);
  return switch (read) {
    Ok<GroupWithMemberCount>(:final value) => Response.json(
      body: groupToDto(changed.value, memberCount: value.memberCount).toJson(),
    ),
    Err<GroupWithMemberCount>() => Response.json(
      body: groupToDto(changed.value, memberCount: 1).toJson(),
    ),
  };
}
