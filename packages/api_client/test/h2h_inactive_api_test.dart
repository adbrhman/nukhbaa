/// NK388: `AdminApi.h2hInactive` reaches `GET /admin/h2h/inactive` and
/// reads the group of the absent and the registered who never predicted.
library;

import 'package:api_client/api_client.dart';
import 'package:contracts/contracts.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'support/mock_transport.dart';

void main() {
  test('h2hInactive: GET /admin/h2h/inactive', () async {
    final ctx = buildTransport(
      (_) async => okJson(const <String, Object?>{
        'players': [
          {
            'user_id': 'u-1',
            'display_name': 'سالم',
            'kind': 'absent',
            'days': 4,
          },
          {
            'user_id': 'u-2',
            'display_name': null,
            'kind': 'never_predicted',
            'days': 61,
          },
          {
            'user_id': 'u-3',
            'display_name': 'ريم',
            'kind': 'never_predicted',
            'days': 9,
          },
        ],
      }),
    );

    final result = await AdminApi(ctx.transport).h2hInactive();

    final list = (result as Ok<H2hInactiveListDto>).value;
    expect(list.absentCount, 1);
    expect(list.neverPredictedCount, 2);
    expect(list.players.first.displayName, 'سالم');
    expect(list.players[1].days, 61);
    final req = ctx.captured.single;
    expect(req.method, 'GET');
    expect(req.url.path, '/admin/h2h/inactive');
  });
}
