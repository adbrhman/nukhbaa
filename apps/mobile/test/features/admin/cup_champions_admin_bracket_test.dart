/// The admin's Elite Cup panel on a bracket month (script 362g): from
/// December 2026 the cup has one title, so the panel lists one champion for
/// the month and its subtitle no longer promises a champion for every path.
/// It runs through the real section, its real provider and the real
/// `LeaderboardsApi`, over the auth harness's fake server.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/admin/screens/sections/cup_champions_admin_section.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: const {'content-type': 'application/json'},
);

Future<http.Response> _serve(http.Request request) async {
  if (request.url.path == '/cup-champions' && request.method == 'GET') {
    return _json(<String, Object?>{
      'schema_version': 1,
      'champions': <Object?>[
        <String, Object?>{
          'month_start': '2026-12-01',
          'place': 1,
          'how': 'final',
          'user_id': 'u-1',
          'display_name': 'Layla',
          'decided_at': '2026-12-04T12:00:00.000Z',
        },
      ],
    });
  }
  return http.Response('not found', 404);
}

Future<void> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
  final harness = buildAuthHarness(_serve, seedToken: 'admin-jwt');
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      retry: (retryCount, error) => null,
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(body: CupChampionsAdminSection()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a December month lists its one champion and no other path', (
    tester,
  ) async {
    await _open(tester);
    expect(find.text('ديسمبر 2026'), findsOneWidget);
    expect(
      find.byKey(const Key('admin.cup.champion.2026-12-01.1')),
      findsOneWidget,
    );
    expect(find.text('Layla'), findsOneWidget);
    expect(find.text('كأس النخبة · فاز في النهائي'), findsOneWidget);
    expect(
      find.byKey(const Key('admin.cup.champion.2026-12-01.2')),
      findsNothing,
    );
    expect(
      find.byKey(const Key('admin.cup.setPhoto.2026-12-01.1')),
      findsOneWidget,
    );
  });

  testWidgets('the subtitle names the single title from December 2026', (
    tester,
  ) async {
    await _open(tester);
    expect(
      find.textContaining('لقب واحد للكأس من ديسمبر 2026'),
      findsOneWidget,
    );
    expect(find.textContaining('بطل كل مسار'), findsNothing);
  });
}
