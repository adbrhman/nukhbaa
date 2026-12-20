import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/player_export_jobs.dart';
import 'package:server/http/request_scope.dart';
import 'package:shared/shared.dart';

/// `POST /admin/participants/{id}/export/jobs?scope=&format=` (tmo10c):
/// starts the one-player export as a job and answers AT ONCE `202`
/// `{"job_id": ..., "status": "running"}`. The file is built after the
/// answer; `GET .../jobs/{jobId}` says when it is ready and
/// `GET .../jobs/{jobId}/file` hands it over. The query is the one of
/// `GET .../export` (`scope`, `format`, `id_kind`, `month`).
///
/// The admin role is checked here, before a job is made, so a non-admin
/// cannot take a place; the owner gate and the audit record stay in the
/// use-case, which the job runs (a refusal there is a failed job). The same
/// ask by the same account while a job runs or keeps its file is answered
/// with that job, not a second one; when the server is already running as
/// many jobs as it allows the answer is `503` `admin.export_busy`.
Future<Response> onRequest(RequestContext context, String id) async {
  if (context.request.method != HttpMethod.post) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }
  final root = await context.read<Future<CompositionRoot>>();
  final principal = context.read<AuthenticatedUser>();
  final query = context.request.uri.queryParameters;
  final scope = query['scope'];
  final format = query['format'];
  if (scope == null || format == null) {
    return Response(
      statusCode: HttpStatus.badRequest,
      body: 'scope and format are required',
    );
  }
  final idKind = query['id_kind'];
  if (idKind != null && idKind != 'user' && idKind != 'participant') {
    return Response(
      statusCode: HttpStatus.badRequest,
      body: 'id_kind must be user or participant',
    );
  }
  final byParticipant = idKind == 'participant';
  final parsedMonth = parsePlayerExportMonth(query['month']);
  if (!parsedMonth.valid) {
    return Response(
      statusCode: HttpStatus.badRequest,
      body: 'month must be YYYY-MM',
    );
  }
  final month = parsedMonth.month;
  final auth = Authorization.requireRole(principal, PlatformRole.admin);
  if (auth is Err<AuthenticatedUser>) return errorResponse(auth.error);

  final requestId = RequestScope.current?.requestId ?? '-';
  final job = playerExportJobs.start(
    ownerId: principal.userId.value,
    key: playerExportJobKey(
      userId: id,
      byParticipant: byParticipant,
      scope: scope,
      format: format,
      month: month,
    ),
    work: () => buildPlayerExportFile(
      exportPlayerDetails: root.exportPlayerDetails,
      fonts: root.exportFonts,
      principal: principal,
      userId: id,
      byParticipant: byParticipant,
      scope: scope,
      format: format,
      month: month,
      requestId: requestId,
    ),
  );
  if (job == null) {
    return errorResponse(
      const AppError.transient(
        'admin.export_busy',
        'Other exports are still running. Try again in a minute.',
      ),
    );
  }
  return Response.json(
    statusCode: HttpStatus.accepted,
    body: <String, Object?>{'job_id': job.id, 'status': job.state.name},
  );
}
