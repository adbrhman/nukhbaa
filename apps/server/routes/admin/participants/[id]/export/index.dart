import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/player_export_generator.dart';
import 'package:server/http/request_scope.dart';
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
  // 435: `month=YYYY-MM` keeps one month; absent keeps every month.
  DateTime? month;
  final monthParam = context.request.uri.queryParameters['month'];
  if (monthParam != null && monthParam.isNotEmpty) {
    final match = RegExp(r'^(\d{4})-(0[1-9]|1[0-2])$').firstMatch(monthParam);
    if (match == null) {
      return Response(
        statusCode: HttpStatus.badRequest,
        body: 'month must be YYYY-MM',
      );
    }
    month = DateTime.utc(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
    );
  }
  // tmo10b: the clock of the export, written as one `[export-timing]` line.
  final total = Stopwatch()..start();
  final result = await root.exportPlayerDetails(
    principal: principal,
    userId: id,
    byParticipant: byParticipant,
    scope: scope,
    format: format,
    month: month,
  );
  final readMs = total.elapsedMilliseconds;
  return switch (result) {
    Ok(:final value) => await _file(
      root,
      value,
      scope,
      format,
      month,
      total,
      readMs,
    ),
    Err(:final error) => errorResponse(error),
  };
}

// tmo10b: one line, numbers only, beside the `[slow-request]` one.
void _logTiming(
  PlayerExportData data,
  String scope,
  String format,
  Stopwatch total,
  int readMs,
  Map<String, int> parts,
) {
  // ignore: avoid_print
  print(
    playerExportTimingLine(
      requestId: RequestScope.current?.requestId ?? '-',
      format: format,
      scope: scope,
      rows: playerExportRowCount(data),
      readMs: readMs,
      totalMs: total.elapsedMilliseconds,
      parts: parts,
    ),
  );
}

Future<Response> _file(
  CompositionRoot root,
  (PlayerExportData, bool) read,
  String scope,
  String format,
  DateTime? month,
  Stopwatch total,
  int readMs,
) async {
  final (data, truncated) = read;
  final name = playerExportFileName(
    data.shortId,
    scope,
    format,
    DateTime.now().toUtc(),
    month: month,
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
    final (bytes, parts) = await buildPlayerPdfOffLoopTimed(
      data,
      truncated,
      root.exportFonts,
      scope: scope,
      month: month,
    );
    _logTiming(data, scope, format, total, readMs, parts);
    return Response.bytes(
      body: bytes,
      headers: {
        'content-type': playerExportContentType(format),
        'content-disposition': 'attachment; filename="$name"',
      },
    );
  }
  final build = Stopwatch()..start();
  final bytes = buildPlayerExcel(data, truncated);
  _logTiming(data, scope, format, total, readMs, <String, int>{
    'build_ms': build.elapsedMilliseconds,
    'kb': bytes.length ~/ 1024,
  });
  return Response.bytes(
    body: bytes,
    headers: {
      'content-type': playerExportContentType(format),
      'content-disposition': 'attachment; filename="$name"',
    },
  );
}
