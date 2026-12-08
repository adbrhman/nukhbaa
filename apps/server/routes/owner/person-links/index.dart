import 'dart:io';

import 'package:application/application.dart';
import 'package:contracts/contracts.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/admin_dto_mapper.dart';
import 'package:server/http/error_envelope.dart';
import 'package:shared/shared.dart';

// NK287_01
/// `GET /owner/person-links` -- every person the owner admin linked, each
/// with its accounts, the main one first (`OwnerPersonLinks`, script 263,
/// migration 0209). An owner seat alone: anyone else gets the
/// owner gate's `404` (script 287). `405` on any non-GET method.
Future<Response> onRequest(RequestContext context) async {
  if (context.request.method != HttpMethod.get) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final links = root.ownerPersonLinks;
  if (links == null) {
    return errorResponse(
      const AppError.transient(
        'admin.person_links_unavailable',
        'The linked accounts are unavailable',
      ),
    );
  }
  final result = await links.list(principal: context.read<AuthenticatedUser>());

  return switch (result) {
    Ok<List<LinkedPerson>>(:final value) => Response.json(
      body: PersonLinksDto(
        people: [
          for (final LinkedPerson person in value)
            LinkedPersonDto(
              mainId: person.main.value,
              accounts: [
                for (final LinkedAccount account in person.accounts)
                  LinkedAccountDto(
                    // NKSEC06D_09: behind ownerGate, whole address.
                    user: userSummaryToDto(account.user, fullEmail: true),
                    counted: account.counted,
                    hidden: account.hidden,
                  ),
              ],
            ),
        ],
      ).toJson(),
    ),
    Err<List<LinkedPerson>>(:final error) => errorResponse(error),
  };
}
