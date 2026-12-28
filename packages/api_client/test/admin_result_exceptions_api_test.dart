import 'package:api_client/api_client.dart';
import 'package:contracts/contracts.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'support/mock_transport.dart';

void main() {
  test('GET /admin/result-exceptions reads each match and why', () async {
    final ctx = buildTransport(
      (_) async => okJson(const {
        'items': [
          {
            'fixture_id': '00000000-0156-4000-8000-0000000000f1',
            'reason': 'overdue',
            'kickoff_at': '2026-12-20T15:00:00.000Z',
          },
        ],
      }),
    );

    final result = await AdminApi(ctx.transport).resultExceptions();

    final list = (result as Ok<ResultExceptionListDto>).value;
    expect(list.items.single.reason, 'overdue');
    expect(ctx.captured.single.method, 'GET');
    expect(ctx.captured.single.url.path, '/admin/result-exceptions');
  });
}
