import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/http/player_export_generator.dart';
import 'package:server/http/player_export_jobs.dart';

/// `GET /admin/participants/{id}/export/jobs/{jobId}/file` (tmo10c): the
/// finished file of an export job, the same bytes and headers as
/// `GET .../export`. `404` when the job is unknown, forgotten or another
/// account's; `409` while it is not ready (the app asks the status first).
/// The file stays available for ten minutes, so a lost answer can be asked
/// again.
Future<Response> onRequest(
  RequestContext context,
  String id,
  String jobId,
) async {
  if (context.request.method != HttpMethod.get) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }
  final principal = context.read<AuthenticatedUser>();
  final job = playerExportJobs.find(jobId, principal.userId.value);
  if (job == null) return Response(statusCode: HttpStatus.notFound);
  final bytes = job.bytes;
  final name = job.fileName;
  if (job.state != PlayerExportJobState.ready ||
      bytes == null ||
      name == null) {
    return Response(statusCode: HttpStatus.conflict);
  }
  final format = name.endsWith('.pdf') ? 'pdf' : 'xlsx';
  return Response.bytes(
    body: bytes,
    headers: {
      'content-type': playerExportContentType(format),
      'content-disposition': 'attachment; filename="$name"',
    },
  );
}
