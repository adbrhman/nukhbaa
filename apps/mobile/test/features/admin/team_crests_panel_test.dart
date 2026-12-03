/// The owner's list of teams with no crest (script 401b2a, over the crests
/// tab of script 266), through the real screen, the real providers and the
/// real `TeamsApi` over the auth harness's fake server: a team that draws a
/// club crest, an uploaded crest or a flag is not listed; the rest are, found
/// by search a page at a time; and the list says why it shows nothing when
/// the club crests are off or the phone holds none yet. Also drawn at 360px
/// with text x2.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/crests/club_crests.dart';
import 'package:mobile/features/admin/screens/sections/club_crests_section.dart';
import 'package:mobile/features/admin/screens/sections/team_crests_panel.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';
import '../../support/team_marks.dart';

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: const {'content-type': 'application/json'},
);

Map<String, Object?> _team(String id, String name) => <String, Object?>{
  'schema_version': 1,
  'id': id,
  'name': name,
  'short_name': null,
  'crest_url': null,
  'league_id': null,
};

/// Five teams: a club whose crest is in the owner's list (by name), a country
/// (its flag ships with the app), a team the owner uploaded a crest for, and
/// two with nothing.
final List<Map<String, Object?>> _catalog = <Map<String, Object?>>[
  _team('t-arsenal', 'Arsenal'),
  _team('t-france', 'France'),
  _team('t-up', 'Uploaded FC'),
  _team('t-zed', 'Zed United'),
  _team('t-quux', 'Quux Town'),
];

final class _Server {
  _Server({this.clubsEnabled = true, List<Map<String, Object?>>? teams})
    : teams = teams ?? _catalog;

  final bool clubsEnabled;
  final List<Map<String, Object?>> teams;
  bool teamsFail = false;
  final List<http.Request> requests = <http.Request>[];

  int get catalogReads =>
      requests.where((http.Request r) => r.url.path == '/teams').length;

  Future<http.Response> handle(http.Request request) async {
    requests.add(request);
    switch (request.url.path) {
      case '/owner/crests':
        return _json(<String, Object?>{
          'schema_version': 1,
          'clubs_enabled': clubsEnabled,
          'crests': <Map<String, Object?>>[
            <String, Object?>{'slug': 'arsenal', 'status': 'active'},
          ],
          'events': <Object?>[],
        });
      case '/teams':
        if (teamsFail) return errorEnvelope(500, 'internal.error', 'boom');
        return _json(teams);
    }
    return okMe(sampleUser);
  }
}

/// What a phone holds once the list was read: the club crest of Arsenal and
/// the crest uploaded for `t-up`.
Future<ClubCrests> _held() async {
  final ClubCrests crests = await crestsHoldingTeams(
    const <String>['t-up'],
    slugs: const <String>['arsenal'],
  );
  addTearDown(crests.dispose);
  return crests;
}

Future<void> _open(
  WidgetTester tester,
  _Server server,
  ClubCrests? crests, {
  double height = 6000,
  double textScale = 1.0,
}) async {
  final Size size = Size(1080, height);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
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
        builder: (BuildContext context, Widget? child) => crests == null
            ? child!
            : ClubCrestScope(crests: crests, child: child!),
        home: MediaQuery(
          data: MediaQueryData(
            size: size / 3.0,
            textScaler: TextScaler.linear(textScale),
          ),
          child: const Scaffold(body: ClubCrestsSection()),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _row(String id) => find.byKey(Key('admin.teamCrests.row.$id'));

void main() {
  testWidgets('lists the teams that draw no crest, no upload and no flag', (
    tester,
  ) async {
    final ClubCrests crests = await _held();
    await _open(tester, _Server(), crests);

    expect(find.text('بلا شعار: 2 من 5'), findsOneWidget);
    expect(_row('t-zed'), findsOneWidget);
    expect(_row('t-quux'), findsOneWidget);
    // A club crest by name, a flag and an uploaded crest each draw a mark.
    expect(_row('t-arsenal'), findsNothing);
    expect(_row('t-france'), findsNothing);
    expect(_row('t-up'), findsNothing);
    // The crests tab itself is still there under it.
    expect(find.byKey(const Key('admin.crests.row.arsenal')), findsOneWidget);
  });

  testWidgets('a team the phone holds no upload for is listed', (tester) async {
    final ClubCrests crests = await crestsHoldingTeams(
      const <String>[],
      slugs: const <String>['arsenal'],
    );
    addTearDown(crests.dispose);
    await _open(tester, _Server(), crests);

    expect(find.text('بلا شعار: 3 من 5'), findsOneWidget);
    expect(_row('t-up'), findsOneWidget);
  });

  testWidgets('the search narrows the list by name', (tester) async {
    final ClubCrests crests = await _held();
    await _open(tester, _Server(), crests);

    await tester.enterText(
      find.byKey(const Key('admin.teamCrests.search')),
      'zed',
    );
    await tester.pumpAndSettle();

    expect(_row('t-zed'), findsOneWidget);
    expect(_row('t-quux'), findsNothing);
    expect(find.text('بلا شعار: 2 من 5'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('admin.teamCrests.search')),
      'nobody',
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('admin.teamCrests.empty')), findsOneWidget);
    expect(_row('t-zed'), findsNothing);
  });

  testWidgets(
    'draws one page of a long list, and the search reaches the rest',
    (tester) async {
      String two(int i) => i.toString().padLeft(2, '0');
      final List<Map<String, Object?>> many = <Map<String, Object?>>[
        for (int i = 0; i < 40; i++) _team('n${two(i)}', 'Nobody ${two(i)}'),
      ];
      final ClubCrests crests = await _held();
      await _open(tester, _Server(teams: many), crests);

      expect(find.text('بلا شعار: 40 من 40'), findsOneWidget);
      expect(_row('n00'), findsOneWidget);
      expect(_row('n${two(teamCrestsPageSize - 1)}'), findsOneWidget);
      expect(_row('n${two(teamCrestsPageSize)}'), findsNothing);
      expect(
        find.text('يظهر $teamCrestsPageSize من 40: اكتب للبحث'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const Key('admin.teamCrests.search')),
        'nobody 35',
      );
      await tester.pumpAndSettle();

      expect(_row('n35'), findsOneWidget);
      expect(find.byKey(const Key('admin.teamCrests.more')), findsNothing);
    },
  );

  testWidgets('says every team has a crest when none is bare', (tester) async {
    final ClubCrests crests = await _held();
    await _open(
      tester,
      _Server(teams: <Map<String, Object?>>[_team('t-france', 'France')]),
      crests,
    );

    expect(find.byKey(const Key('admin.teamCrests.none')), findsOneWidget);
    expect(find.byKey(const Key('admin.teamCrests.search')), findsNothing);
  });

  testWidgets('with the club crests off it says so and asks for no teams', (
    tester,
  ) async {
    final ClubCrests crests = await _held();
    final _Server server = _Server(clubsEnabled: false);
    await _open(tester, server, crests);

    expect(find.byKey(const Key('admin.teamCrests.off')), findsOneWidget);
    expect(_row('t-zed'), findsNothing);
    expect(server.catalogReads, 0);
  });

  testWidgets('a phone holding no crest yet lists nothing and asks for none', (
    tester,
  ) async {
    final ClubCrests crests = await crestsHoldingTeams(const <String>[]);
    addTearDown(crests.dispose);
    final _Server server = _Server();
    await _open(tester, server, crests);

    expect(find.byKey(const Key('admin.teamCrests.notReady')), findsOneWidget);
    expect(_row('t-zed'), findsNothing);
    expect(server.catalogReads, 0);
  });

  testWidgets('without a crest scope it lists nothing either', (tester) async {
    final _Server server = _Server();
    await _open(tester, server, null);

    expect(find.byKey(const Key('admin.teamCrests.notReady')), findsOneWidget);
    expect(server.catalogReads, 0);
  });

  testWidgets('a failed catalog read says so, and retrying lists the teams', (
    tester,
  ) async {
    final ClubCrests crests = await _held();
    final _Server server = _Server()..teamsFail = true;
    await _open(tester, server, crests);

    expect(find.byKey(const Key('admin.teamCrests.loadError')), findsOneWidget);
    expect(_row('t-zed'), findsNothing);

    server.teamsFail = false;
    await tester.tap(find.byKey(const Key('admin.teamCrests.retry')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('admin.teamCrests.loadError')), findsNothing);
    expect(_row('t-zed'), findsOneWidget);
  });

  testWidgets('fits a 360px phone at text x2', (tester) async {
    final ClubCrests crests = await _held();
    await _open(tester, _Server(), crests, textScale: 2.0);

    expect(_row('t-zed'), findsOneWidget);
    expect(_row('t-quux'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
