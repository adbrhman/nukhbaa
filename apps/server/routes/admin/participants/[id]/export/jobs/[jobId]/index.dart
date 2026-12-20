import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/http/player_export_jobs.dart';

/// `GET /admin/participants/{id}/export/jobs/{jobId}` (tmo10c): where the
/// export job stands, in a few bytes: `{"status": "running"}`,
/// `{"status": "ready"}`, `{"status": "failed", "code": ..., "message":
/// ...}`, or `{"status": "gone"}` when the job is unknown, forgotten (a
/// finished job is kept ten minutes) or another account's. Always `200`:
/// a question about a job is never an error of its own.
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
  if (job == null) {
    return Response.json(body: const <String, Object?>{'status': 'gone'});
  }
  final error = job.error;
  return Response.json(
    body: <String, Object?>{
      'status': job.state.name,
      if (job.state == PlayerExportJobState.failed && error != null) ...{
        'code': error.code,
        'message': error.message,
      },
    },
  );
}
