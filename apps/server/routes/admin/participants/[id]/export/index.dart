import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/player_export_generator.dart';
import 'package:shared/shared.dart';

/// `GET /admin/participants/{id}/export?scope=&format=` (NK429): the
/// owner's one-player export, beside the ledger route with the same
/// middleware (`/admin` is behind `bearerAuth`) and the same error
/// envelope. The id is the player's USER id, the key every admin tool
/// picks players by.
///
/// The use-case gates the owner seat and records
/// `player_export_generated` BEFORE the bytes are built; a failed audit
/// write refuses the file (Security ADR 2.4). A non-owner admin is `409`
/// `admin.owner_only`, an unknown player `409`
/// `admin.participant_not_found`, a bad scope or format `400`, and a
/// non-GET method `405`.
///
/// A PDF without the Arabic font files is refused `503` (decision
/// 2-ج: never broken Arabic in a file, and Excel always works).
Future<Response> onRequest(RequestContext context, String id) async {
  if (context.request.method != HttpMethod.get) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }
  final root = await context.read<Future<CompositionRoot>>();
  final principal = context.read<AuthenticatedUser>();
  final scope = context.request.uri.queryParameters['scope'];
  final format = context.request.uri.queryParameters['format'];
  if (scope == null || format == null) {
    return Response(
      statusCode: HttpStatus.badRequest,
      body: 'scope and format are required',
    );
  }
  // NK430: the boards carry a season-participant id; `id_kind=participant`
  // says the path id is that one, resolved to the account on the server.
  final idKind = context.request.uri.queryParameters['id_kind'];
  if (idKind != null && idKind != 'user' && idKind != 'participant') {
    return Response(
      statusCode: HttpStatus.badRequest,
      body: 'id_kind must be user or participant',
    );
  }
  final byParticipant = idKind == 'participant';
  final result = await root.exportPlayerDetails(
    principal: principal,
    userId: id,
    byParticipant: byParticipant,
    scope: scope,
    format: format,
  );
  return switch (result) {
    Ok(:final value) => await _file(root, value, scope, format),
    Err(:final error) => errorResponse(error),
  };
}

Future<Response> _file(
  CompositionRoot root,
  (PlayerExportData, bool) read,
  String scope,
  String format,
) async {
  final (data, truncated) = read;
  final name = playerExportFileName(
    data.shortId,
    scope,
    format,
    DateTime.now().toUtc(),
  );
  if (format == 'pdf') {
    if (!root.exportFonts.available) {
      return errorResponse(
        const AppError.transient(
          'admin.export_pdf_disabled',
          'The PDF is not available: the Arabic font is missing on the '
              'server. Export an Excel file instead.',
        ),
      );
    }
    final bytes = await buildPlayerPdf(data, truncated, root.exportFonts);
    return Response.bytes(
      body: bytes,
      headers: {
        'content-type': playerExportContentType(format),
        'content-disposition': 'attachment; filename="$name"',
      },
    );
  }
  final bytes = buildPlayerExcel(data, truncated);
  return Response.bytes(
    body: bytes,
    headers: {
      'content-type': playerExportContentType(format),
      'content-disposition': 'attachment; filename="$name"',
    },
  );
}
