/// The panel's search (adm07b), from the home bar through the real reads: a
/// section by another word, this month's match and its sheet, a player's
/// name carried to the players page, and 360px at text x2.
library;

import 'dart:convert';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/admin/admin_hub_screen.dart';
import 'package:mobile/features/admin/admin_providers.dart';
import 'package:mobile/features/admin/admin_support_providers.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';
import '../../support/tap_targets.dart';

const String _match = '11111111-1111-4111-8111-111111111111';
const String _user = '22222222-2222-4222-8222-222222222222';
const String _fixtures = '/seasons/m-10/fixtures';

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: const {'content-type': 'application/json'},
);

final List<Uri> _asked = <Uri>[];

Future<http.Response> _handle(http.Request request) async {
  _asked.add(request.url);
  final String path = request.url.path;
  if (path == '/months') {
    return _json(<Object?>[
      <String, Object?>{
        'id': 'm-10',
        'competition_id': 'c-1',
        'label': '10/2026',
        'start_at': '2026-09-30T21:00:00Z',
        'end_at': '2026-10-31T21:00:00Z',
      },
    ]);
  }
  if (path == _fixtures) {
    return _json(<Object?>[
      <String, Object?>{
        'schema_version': 1,
        'season_id': 'm-10',
        'fixture_id': _match,
        'home_team': 'Real',
        'away_team': 'Sevilla',
        'kickoff_at': '2026-10-20T18:00:00Z',
        'hidden': true,
      },
    ]);
  }
  if (path == '/admin/users') {
    return _json({
      'schema_version': 1,
      'users': [
        {
          'schema_version': 1,
          'id': _user,
          'email': 'semo@t.io',
          'display_name': 'Semo',
          'status': 'active',
        },
      ],
    });
  }
  return okMe(sampleUser);
}

/// Opens the panel on a 360px phone [height] high, then the search.
Future<void> _openSearch(
  WidgetTester tester, {
  double height = 1600,
  double scale = 1,
}) async {
  _asked.clear();
  tester.view.physicalSize = Size(360, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final harness = buildAuthHarness(_handle, seedToken: 'admin-jwt');
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...harness.overrides,
        adminDashboardProvider.overrideWith(
          (ref) async => const AdminDashboardSnapshot(
            stats: UserStatsDto(total: 0, active: 0, suspended: 0),
            auditLog: AuditLogDto(entries: []),
            competitions: [],
            currentMonthFixtures: [],
          ),
        ),
        adminSupportWaitingProvider.overrideWith((ref) async => 0),
        adminAttentionProvider.overrideWith(
          (ref) async => const AdminAttention(criticalErrors: 0),
        ),
        adminMonthPulseProvider.overrideWith(
          (ref) async =>
              const AdminMonthPulse(current: null, board: null, uncrowned: []),
        ),
        adminRetentionProvider.overrideWith(
          (ref) async => const AdminRetentionDto(
            today: '2026-09-28',
            weeks: [
              RetentionWeekDto(
                weekStart: '2026-09-28',
                complete: false,
                activeUsers: 0,
                active3Plus: 0,
                leagueActive: 0,
                leagueActive3Plus: 0,
                leagueMembers: 0,
                leagueReturned: null,
              ),
            ],
            cohorts: [],
          ),
        ),
      ],
      retry: (retryCount, error) => null,
      child: MaterialApp(
        locale: const Locale('ar'),
        theme: AppTheme.dark,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const AdminHubScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await _tap(tester, 'admin.hub.search');
  await expectTapTargets(tester); // NKadm09d
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const Key('admin.search.field')), text);
  await tester.pumpAndSettle();
}

Finder _section(String name) => find.byKey(Key('admin.search.section.$name'));

void main() {
  testWidgets('a section is found by another word and opens', (tester) async {
    await _openSearch(tester);

    // The last of them is built, so the owner's are truly not listed.
    expect(_section('audit'), findsOneWidget);
    expect(_section('owner'), findsNothing);
    expect(_section('errorLog'), findsNothing);
    expect(_asked.where((Uri u) => u.path == _fixtures), isEmpty);

    // Typed with a ha, written with a ta marbuta.
    await _type(tester, 'حركه');
    expect(_section('ledger'), findsOneWidget);
    expect(_section('fixtures'), findsNothing);

    await _tap(tester, 'admin.search.section.ledger');
    expect(find.byKey(const Key('admin.search')), findsNothing);
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('سجل النقاط'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a team finds a hidden match and opens its sheet', (
    tester,
  ) async {
    await _openSearch(tester);
    await _type(tester, 'sevil');

    await _tap(tester, 'admin.search.match.$_match');

    expect(find.byKey(const Key('admin.matches.sheet')), findsOneWidget);
    expect(find.byKey(const Key('admin.matches.edit.$_match')), findsOneWidget);
  });

  testWidgets('a name goes to the players page and is looked for', (
    tester,
  ) async {
    await _openSearch(tester);
    await _type(tester, 'semo');

    await _tap(tester, 'admin.search.player');

    expect(find.byKey(const Key('admin.tabMenu.players')), findsOneWidget);
    expect(
      find.byKey(const Key('admin.users.predictionSearch.result.$_user')),
      findsOneWidget,
    );
    expect(
      _asked.where((Uri u) => u.path == '/admin/users').last.query,
      contains('semo'),
    );
  });

  testWidgets('a 360px phone with text x2 draws without overflow', (
    tester,
  ) async {
    await _openSearch(tester, height: 800, scale: 2);
    await _type(tester, 'real');

    expect(find.byKey(const Key('admin.search.player')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
