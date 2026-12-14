/// The system on an incoming invitation, through the real inbox, the real
/// `GroupsApi` and a fake server: the row names who invited, the league and
/// its system; an invitation from a server that predates the field reads as
/// monthly, and a system this app does not know is left out, not shown raw.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/notifications/notifications_screen.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: const {'content-type': 'application/json'},
);

Future<void> _pump(WidgetTester tester, {required Object? system}) async {
  final harness = buildAuthHarness((request) async {
    final String path = request.url.path;
    if (path == '/notifications') {
      return _json(<String, Object?>{
        'schema_version': 2,
        'recipient_id': 'u-1',
        'unread_count': 0,
        'notifications': <Object?>[
          <String, Object?>{
            'schema_version': 2,
            'id': 'n1',
            'recipient_id': 'u-1',
            'kind': 'group_invited',
            'read': true,
            'created_at': '2026-10-07T12:00:00Z',
            'group_id': 'g-1',
            'actor_user_id': 'u-2',
          },
        ],
      });
    }
    if (path == '/groups/invitations') {
      return _json(<String, Object?>{
        'schema_version': 1,
        'invitations': <Object?>[
          <String, Object?>{
            'id': 'i-1',
            'group_id': 'g-1',
            'group_name': 'Office',
            'inviter_name': 'Sara',
            'status': 'pending',
            'created_at': '2026-10-07T12:00:00.000Z',
            if (system != null) 'system': system,
          },
        ],
      });
    }
    return http.Response('not found', 404);
  }, seedToken: 'jwt');
  addTearDown(harness.dispose);
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      retry: (retryCount, error) => null,
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: AppTheme.dark,
        home: const NotificationsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String _systemLine(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('groupInvite.system.i-1'))).data!;

void main() {
  testWidgets('the row shows who invited, the league and its system', (
    tester,
  ) async {
    await _pump(tester, system: 'weekly');

    final String text = tester
        .widget<Text>(find.byKey(const Key('groupInvite.text.i-1')))
        .data!;
    expect(text, contains('Sara'));
    expect(text, contains('Office'));
    expect(_systemLine(tester), 'النظام: أسبوعي');
    expect(find.byKey(const Key('groupInvite.accept.i-1')), findsOneWidget);
  });

  testWidgets('an invitation without the field reads as monthly', (
    tester,
  ) async {
    await _pump(tester, system: null);

    expect(_systemLine(tester), 'النظام: شهري');
  });

  testWidgets('a system the app does not know is left out', (tester) async {
    await _pump(tester, system: 'chess');

    expect(find.byKey(const Key('groupInvite.system.i-1')), findsNothing);
    expect(find.byKey(const Key('groupInvite.accept.i-1')), findsOneWidget);
    expect(find.textContaining('chess'), findsNothing);
  });
}
