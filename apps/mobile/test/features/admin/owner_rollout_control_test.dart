/// The owner sets the share of players the challenge rooms are open to
/// (rdm08b), through the real providers and the real `AdminApi`, over the
/// auth harness's fake server. Also drawn at 360px with text x2.
library;

import 'dart:convert';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/admin/screens/sections/owner_switches_section.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';

const AuthenticatedUserDto _owner = AuthenticatedUserDto(
  userId: 'u-owner-id',
  role: 'admin',
  status: 'active',
  email: 'owner@example.com',
  isOwner: true,
);

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: const {'content-type': 'application/json'},
);

final class _Server {
  _Server({this.share = 100});

  /// Null is a switch that takes no share.
  int? share;
  final List<http.Request> puts = <http.Request>[];

  Map<String, Object?> _line() => {
    'key': 'friend_duels',
    'is_on': true,
    'reason': null,
    'changed_by': null,
    'changed_at': '2026-12-29T00:00:00.000Z',
    if (share != null) 'rollout_percent': share,
  };

  Future<http.Response> handle(http.Request request) async {
    if (request.url.path == '/owner/switches') {
      return _json({
        'schema_version': 1,
        'switches': [_line()],
      });
    }
    if (request.method == 'PUT') {
      puts.add(request);
      share =
          (jsonDecode(request.body) as Map<Object?, Object?>)['rollout_percent']
              as int?;
      return _json(_line());
    }
    return okMe(_owner);
  }
}

Future<void> _open(
  WidgetTester tester,
  _Server server, {
  double textScale = 1.0,
}) async {
  const Size size = Size(1080, 2340);
  const double ratio = 3.0;
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = ratio;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final harness = buildAuthHarness(server.handle, seedToken: 'admin-jwt');
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      child: MaterialApp(
        locale: const Locale('ar'),
        home: MediaQuery(
          data: MediaQueryData(
            size: size / ratio,
            textScaler: TextScaler.linear(textScale),
          ),
          child: const Scaffold(
            body: OwnerSwitchesSection(part: OwnerSwitchesPart.rooms),
          ),
        ),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

void main() {
  const Key quarter = Key('admin.switches.friend_duels.share.25');

  testWidgets('narrows the rooms only with a reason', (tester) async {
    final server = _Server();
    await _open(tester, server);

    await _tap(tester, quarter);
    expect(server.puts, isEmpty);
    await tester.enterText(
      find.byKey(const Key('admin.confirm.reason')),
      'تجربة',
    );
    await tester.pumpAndSettle();
    await _tap(tester, const Key('admin.confirm.ok'));

    expect(server.puts.single.url.path, '/owner/switches/friend_duels');
    expect(jsonDecode(server.puts.single.body), {
      'rollout_percent': 25,
      'reason': 'تجربة',
    });
    expect(tester.widget<ChoiceChip>(find.byKey(quarter)).selected, isTrue);
  });

  testWidgets('a switch without a share shows no choices', (tester) async {
    await _open(tester, _Server(share: null));

    expect(find.byType(ChoiceChip), findsNothing);
  });

  testWidgets('fits 360px with text x2', (tester) async {
    await _open(tester, _Server(share: 25), textScale: 2);

    expect(tester.takeException(), isNull);
    expect(find.byKey(quarter), findsOneWidget);
  });
}
