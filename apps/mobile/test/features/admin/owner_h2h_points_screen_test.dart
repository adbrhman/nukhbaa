/// NK452c: the owner's points screen over the real providers and the real
/// `AdminApi`, and its button on the owner's head-to-head tab.
library;

import 'dart:convert';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/admin/screens/sections/owner_h2h_points_screen.dart';
import 'package:mobile/features/admin/screens/sections/owner_h2h_section.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';

const AuthenticatedUserDto _owner = AuthenticatedUserDto(
  userId: 'u-owner-id',
  role: 'admin',
  status: 'active',
  email: 'owner@example.com',
  isOwner: true,
);

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: const {'content-type': 'application/json; charset=utf-8'},
);

final class _Server {
  _Server({this.refuse = false});

  final bool refuse;
  final List<http.Request> requests = <http.Request>[];
  final List<Map<String, Object?>> entries = <Map<String, Object?>>[];

  Future<http.Response> handle(http.Request request) async {
    if (request.url.path != '/owner/h2h-points') return okMe(_owner);
    requests.add(request);
    if (request.method == 'GET') {
      return _json({
        'players': [
          {'user_id': 'u1', 'email': null, 'display_name': 'سامي'},
        ],
        'entries': entries,
      });
    }
    if (refuse) {
      return _json({
        'schema_version': 1,
        'code': 'h2h.player_not_moved',
        'message': 'This player did not move this month',
      }, 409);
    }
    final Map<String, Object?> body =
        (jsonDecode(request.body) as Map<Object?, Object?>)
            .cast<String, Object?>();
    entries.add({
      'user_id': body['user_id'],
      'points': body['points'],
      'reason': body['reason'],
      'created_at': '2027-02-05T10:00:00.000Z',
    });
    return _json({'added': true});
  }
}

Future<void> _open(WidgetTester tester, _Server server, Widget home) async {
  tester.view.physicalSize = const Size(1080, 9000);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
  final harness = buildAuthHarness(server.handle, seedToken: 'admin-jwt');
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      retry: (retryCount, error) => null,
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(body: home),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _fillAndConfirm(WidgetTester tester, String points) async {
  await tester.tap(find.byKey(const Key('owner.points.add.u1')));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byKey(const Key('owner.points.dialog.points')),
    points,
  );
  await tester.enterText(
    find.byKey(const Key('owner.points.dialog.reason')),
    'هبوط',
  );
  await tester.pump();
  await tester.tap(find.byKey(const Key('owner.points.dialog.confirm')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the owner tab opens the points screen', (tester) async {
    await _open(tester, _Server(), const OwnerH2hSection());

    await tester.tap(find.byKey(const Key('owner.h2h.points')));
    await tester.pumpAndSettle();

    expect(find.byType(OwnerH2hPointsScreen), findsOneWidget);
    expect(find.text('سامي'), findsOneWidget);
  });

  testWidgets('adds points typed in Arabic digits, then reads again', (
    tester,
  ) async {
    final _Server server = _Server();
    await _open(
      tester,
      server,
      OwnerH2hPointsScreen(today: DateTime(2027, 2, 5)),
    );

    expect(server.requests.single.url.queryParameters['month'], '2027-02-01');
    await _fillAndConfirm(tester, '\u0663');

    final http.Request post = server.requests.singleWhere(
      (r) => r.method == 'POST',
    );
    expect(jsonDecode(post.body), {
      'month': '2027-02-01',
      'user_id': 'u1',
      'points': 3,
      'reason': 'هبوط',
    });
    expect(server.requests.last.method, 'GET');
    expect(find.textContaining('+3'), findsNWidgets(2));
  });

  testWidgets('a refusal is said in Arabic', (tester) async {
    await _open(
      tester,
      _Server(refuse: true),
      OwnerH2hPointsScreen(today: DateTime(2027, 1, 5)),
    );

    await _fillAndConfirm(tester, '-2');

    expect(find.text('هذا اللاعب لم يُنقل في هذا الشهر.'), findsOneWidget);
  });
}
