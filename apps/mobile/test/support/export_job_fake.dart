import 'dart:convert';

import 'package:http/http.dart' as http;

/// The three routes of the export job (tmo10c) as a test double: the start
/// is answered `202` with a job that is already `ready`, the status says
/// `ready`, and the file is [bytes]. Returns null for any other request, so
/// a test handler can fall through to its own answers. [onStart] sees the
/// start request (its query is the export's choice).
http.Response? exportJobAnswer(
  http.Request request, {
  List<int> bytes = const <int>[1, 2, 3, 4],
  void Function(http.Request start)? onStart,
}) {
  const headers = {'content-type': 'application/json'};
  final path = request.url.path;
  if (request.method == 'POST' && path.endsWith('/export/jobs')) {
    onStart?.call(request);
    return http.Response(
      jsonEncode({
        'job_id': 'ab12ab12ab12ab12ab12ab12ab12ab12',
        'status': 'ready',
      }),
      202,
      headers: headers,
    );
  }
  if (path.contains('/export/jobs/') && path.endsWith('/file')) {
    return http.Response.bytes(bytes, 200);
  }
  if (path.contains('/export/jobs/')) {
    return http.Response(
      jsonEncode({'status': 'ready'}),
      200,
      headers: headers,
    );
  }
  return null;
}
