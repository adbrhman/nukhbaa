/// Script adm09c: who did each line of the audit log, through the real
/// section, providers and `AdminApi`, over the auth harness's fake server. An
/// owner seat reads names from `/owner/admins`; anyone else never asks for
/// it and reads "you" or a short id. Also drawn at 360px with text x2.
library;

import 'dart:convert';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/admin/screens/sections/audit_log_section.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';
import '../../support/tap_targets.dart';

const String _mine = 'aaaaaaaa-0000-4000-8000-000000000001';
const String _named = 'bbbbbbbb-0000-4000-8000-000000000002';
const String _gone = 'cccccccc-0000-4000-8000-000000000003';

const AuthenticatedUserDto _owner = AuthenticatedUserDto(
  userId: 'dddddddd-0000-4000-8000-000000000004',
  role: 'admin',
  status: 'active',
  isOwner: true,
);

const AuthenticatedUserDto _admin = AuthenticatedUserDto(
  userId: _mine,
  role: 'admin',
  status: 'active',
);

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: const {'content-type': 'application/json; charset=utf-8'},
);

final class _Server {
  _Server({this.me = _owner, this.namesFail = false});

  final AuthenticatedUserDto me;
  final bool namesFail;
  int namesAsked = 0;

  Future<http.Response> handle(http.Request request) async {
    switch (request.url.path) {
      case '/admin/audit':
        return _json({
          'schema_version': 1,
          'entries': [
            for (final (String id, String actor) in <(String, String)>[
              ('e1', _mine),
              ('e2', _named),
              ('e3', _gone),
            ])
              {
                'id': id,
                'actor_id': actor,
                'action': 'user_suspended',
                'target_ref': 'target',
                'occurred_at': '2026-12-25T09:00:00.000Z',
              },
          ],
        });
      case '/owner/admins':
        namesAsked++;
        if (namesFail) {
          return errorEnvelope(503, 'owner.unavailable', 'unavailable');
        }
        return _json({
          'schema_version': 1,
          'admins': [
            {
              'id': _named,
              'display_name': 'Salem',
              'email': null,
              'active': true,
              'is_owner': false,
            },
          ],
          'changes': <Object>[],
        });
    }
    return okMe(me);
  }
}

Future<void> _open(
  WidgetTester tester,
  _Server server, {
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final harness = buildAuthHarness(server.handle, seedToken: 'admin-jwt');
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      retry: (_, _) => null,
      child: MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const Scaffold(body: AuditLogSection()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await expectTapTargets(tester); // NKadm09d
}

String? _actor(WidgetTester tester, String id) =>
    tester.widget<Text>(find.byKey(Key('admin.audit.actor.$id'))).data;

void main() {
  testWidgets('an owner reads the admin name, else a short id', (tester) async {
    final server = _Server();
    await _open(tester, server);

    expect(server.namesAsked, 1);
    expect(_actor(tester, 'e2'), '\u0645\u0646: Salem');
    expect(
      _actor(tester, 'e3'),
      '\u0645\u0646: \u0645\u0634\u0631\u0641 #cccccccc',
    );
  });

  testWidgets('an admin reads "you" and never asks for the names', (
    tester,
  ) async {
    final server = _Server(me: _admin);
    await _open(tester, server);

    expect(server.namesAsked, 0);
    expect(_actor(tester, 'e1'), '\u0645\u0646: \u0623\u0646\u062a');
    expect(
      _actor(tester, 'e2'),
      '\u0645\u0646: \u0645\u0634\u0631\u0641 #bbbbbbbb',
    );
  });

  testWidgets('names that fail to load leave the log readable', (tester) async {
    await _open(tester, _Server(namesFail: true));

    expect(
      _actor(tester, 'e2'),
      '\u0645\u0646: \u0645\u0634\u0631\u0641 #bbbbbbbb',
    );
    expect(find.byKey(const Key('admin.audit.action.e2')), findsOneWidget);
  });

  testWidgets('fits a 360px phone at text x2', (tester) async {
    await _open(tester, _Server(), textScale: 2.0);

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('admin.audit.actor.e1')), findsOneWidget);
  });
}
