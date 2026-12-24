/// NK388 (owner, 2026-11-30): the admin's tab "الغائبون" through the real
/// section, its real provider and the real `AdminApi`, over the auth
/// harness's fake server: the count of each kind, every player with his
/// days, the empty group, and at 360px with text x2.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/admin/screens/sections/h2h_admin_inactive_tab.dart';
import 'package:mobile/features/admin/screens/sections/h2h_admin_section.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';

http.Response _json(Object body, {int status = 200}) => http.Response(
  jsonEncode(body),
  status,
  headers: const {'content-type': 'application/json'},
);

final class _Server {
  _Server(this.players);

  final List<Map<String, Object?>> players;
  final List<http.Request> requests = <http.Request>[];

  Future<http.Response> handle(http.Request request) async {
    requests.add(request);
    final String path = request.url.path;
    if (path == '/admin/h2h/rounds') {
      return _json(const {
        'month_start': '2026-12-01',
        'starts_on': '2026-12-01',
        'drawn': true,
        'is_pilot': false,
        'rounds': <Object?>[],
        'candidates': <Object?>[],
      });
    }
    if (path == '/admin/h2h/inactive') {
      return _json({'players': players});
    }
    return _json(const {
      'schema_version': 1,
      'code': 'not_found',
      'message': 'no',
    }, status: 404);
  }
}

Future<void> _open(
  WidgetTester tester,
  _Server server, {
  Size size = const Size(1080, 9000),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  // NKadm05c_t4: the platform's scale reaches the pushed page too.
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final harness = buildAuthHarness(server.handle, seedToken: 'admin-jwt');
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      retry: (retryCount, error) => null,
      child: MaterialApp(
        locale: const Locale('ar'),
        home: const Scaffold(body: H2hAdminSection()),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('admin.h2h.tab.inactive')));
  await tester.pumpAndSettle();
}

const List<Map<String, Object?>> _three = <Map<String, Object?>>[
  {'user_id': 'u-1', 'display_name': 'سالم', 'kind': 'absent', 'days': 4},
  {
    'user_id': 'u-2',
    'display_name': null,
    'kind': 'never_predicted',
    'days': 61,
  },
  {
    'user_id': 'u-3',
    'display_name': 'ريم عبدالله الطويلة جدًا في اسمها',
    'kind': 'never_predicted',
    'days': 9,
  },
];

void main() {
  test('days in words', () {
    expect(h2hDaysWords(0), 'اليوم');
    expect(h2hDaysWords(1), 'يوم واحد');
    expect(h2hDaysWords(2), 'يومان');
    expect(h2hDaysWords(9), '9 أيام');
    expect(h2hDaysWords(61), '61 يومًا');
  });

  testWidgets('each kind counted, every player with his days', (tester) async {
    final _Server server = _Server(_three);
    await _open(tester, server);

    expect(
      server.requests.where((r) => r.url.path == '/admin/h2h/inactive'),
      hasLength(1),
    );
    expect(find.text('غائبون تركوا مقاعدهم: 1'), findsOneWidget);
    expect(find.text('سجّلوا منذ أسبوع فأكثر ولم يتوقّعوا: 2'), findsOneWidget);
    expect(find.text('سالم'), findsOneWidget);
    expect(find.text('آخر توقّع منذ 4 أيام'), findsOneWidget);
    expect(find.byKey(const Key('admin.h2h.inactive.u-2')), findsOneWidget);
    expect(find.text('سجّل منذ 61 يومًا ولم يتوقّع'), findsOneWidget);
    expect(find.text('سجّل منذ 9 أيام ولم يتوقّع'), findsOneWidget);
    // No month chips: the group is now, not a month.
    expect(find.byKey(const Key('admin.h2h.month.current')), findsNothing);
  });

  testWidgets('nobody: the empty group', (tester) async {
    await _open(tester, _Server(const <Map<String, Object?>>[]));

    expect(find.byKey(const Key('admin.h2h.inactive.empty')), findsOneWidget);
    expect(find.text('غائبون تركوا مقاعدهم: 0'), findsOneWidget);
  });

  testWidgets('a 360px phone with text x2 draws without overflow', (
    tester,
  ) async {
    await _open(
      tester,
      _Server(_three),
      size: const Size(1080, 12000),
      textScale: 2,
    );

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('admin.h2h.inactive.u-3')), findsOneWidget);
  });
}
