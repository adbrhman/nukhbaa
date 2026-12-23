import 'dart:io';

import 'package:application/application.dart';
import 'package:contracts/contracts.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/admin_dto_mapper.dart';
import 'package:server/http/error_envelope.dart';
import 'package:shared/shared.dart';

/// `GET /admin/duplicate-names` -- every display name more than one account
/// carries (`AdminListDuplicateNames`), as a [DuplicateNamesDto] (`200`). An
/// empty `groups` list means every chosen name is unique. Admin-only; `405`
/// on any non-GET method.
Future<Response> onRequest(RequestContext context) async {
  if (context.request.method != HttpMethod.get) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final principal = context.read<AuthenticatedUser>();

  final result = await root.adminListDuplicateNames(principal: principal);

  // NK453a: read only once the use-case's admin gate let the caller through.
  final concealed = result is Ok<List<DuplicateNameGroup>>
      ? await root.concealOwnerAccounts.concealedFrom(principal)
      : const Result<Set<UserId>>.ok(<UserId>{});
  if (concealed is Err<Set<UserId>>) return errorResponse(concealed.error);
  final Set<UserId> hidden = (concealed as Ok<Set<UserId>>).value;

  // R4 (d5): only an owner seat reads other accounts' e-mail in full.
  // NKSEC06D_05
  final fullEmail =
      result is Ok<List<DuplicateNameGroup>> &&
      await root.adminEmailAccess.mayReadFull(principal);

  return switch (result) {
    Ok<List<DuplicateNameGroup>>(:final value) => Response.json(
      body: DuplicateNamesDto(
        groups: [
          for (final group in value)
            if (ConcealOwnerAccounts.keepsGroup(group.users, hidden))
              [
                for (final user in ConcealOwnerAccounts.visible(
                  group.users,
                  hidden,
                ))
                  userSummaryToDto(user, fullEmail: fullEmail),
              ],
        ],
      ).toJson(),
    ),
    Err<List<DuplicateNameGroup>>(:final error) => errorResponse(error),
  };
}
