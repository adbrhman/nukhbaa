/// «اليوم» and the result sheet (adm04b): from the home page's row to the
/// three writes, through the real API clients over a mocked server.
library;

// NKadm04b_09
import 'dart:convert';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/admin/admin_providers.dart';
import 'package:mobile/features/admin/admin_support_providers.dart';
import 'package:mobile/features/admin/screens/sections/admin_home_section.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/admin_harness.dart';

final DateTime _now = DateTime.utc(2026, 12, 25, 12);

final CurrentMonthFixtureItemDto _waiting = CurrentMonthFixtureItemDto(
  competitionId: 'c-1',
  competitionName: 'Premier League',
  seasonLabel: '12/2026',
  fixture: SeasonFixtureCardDto(
    seasonId: 's-12',
    fixtureId: 'f-wait',
    homeTeam: 'Arsenal',
    awayTeam: 'Chelsea',
    kickoffAt: _now.subtract(const Duration(hours: 4)).toIso8601String(),
  ),
);

http.Response _ok(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: const <String, String>{'content-type': 'application/json'},
);

http.Response _route(http.Request request) =>
    switch ('${request.method} ${request.url.path}') {
      'PUT /fixtures/f-wait/result' => _ok(const <String, Object?>{
        'schema_version': 1,
        'fixture_id': 'f-wait',
        'home_goals': 1,
        'away_goals': 0,
      }),
      'POST /fixtures/f-wait/score' => _ok(
        const FixtureScoresDto(
          fixtureId: 'f-wait',
          scores: <ParticipantFixtureScoreDto>[],
        ).toJson(),
      ),
      'POST /fixtures/f-wait/ledger' => _ok(
        const PostFixtureToLedgerResponseDto(
          fixtureId: 'f-wait',
          appendedEntries: <FixturePointEntryDto>[],
        ).toJson(),
      ),
      _ => errorEnvelope(404, 'test.unrouted', request.url.path),
    };

/// Pumps the home page and opens the waiting match's sheet; the writes sent
/// so far. [refuse] names a write the server turns down once.
Future<List<String>> _open(
  WidgetTester tester, {
  String? refuse,
  Size size = const Size(900, 3000),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final List<String> writes = <String>[];
  bool refused = false;
  final AdminHarness harness = buildAdminHarness((request) async {
    final String call = '${request.method} ${request.url.path}';
    if (request.method != 'GET') writes.add(call);
    if (call == refuse && !refused) {
      refused = true;
      return errorEnvelope(409, 'test.refused', 'refused');
    }
    return _route(request);
  });
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...harness.overrides,
        adminDashboardProvider.overrideWith(
          (ref) async => AdminDashboardSnapshot(
            stats: const UserStatsDto(total: 0, active: 0, suspended: 0),
            auditLog: const AuditLogDto(entries: <AuditEntryDto>[]),
            competitions: const <CompetitionDto>[],
            currentMonthFixtures: <CurrentMonthFixtureItemDto>[_waiting],
          ),
        ),
        adminOwnerSeatProvider.overrideWithValue(false),
        adminSupportWaitingProvider.overrideWith((ref) async => 0),
        adminMonthPulseProvider.overrideWith(
          (ref) async =>
              const AdminMonthPulse(current: null, board: null, uncrowned: []),
        ),
        adminRetentionProvider.overrideWith(
          (ref) async => const AdminRetentionDto(
            today: '2026-12-25',
            weeks: <RetentionWeekDto>[],
            cohorts: <RetentionCohortDto>[],
          ),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: AdminHomeSection(onNavigate: (_) {}, now: () => _now),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await _tap(tester, 'admin.dashboard.today.result.f-wait');
  return writes;
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

/// Picks 1-0.
Future<void> _pickOneNil(WidgetTester tester) async {
  await _tap(tester, 'admin.resultSheet.home.plus');
  await _tap(tester, 'admin.resultSheet.home.plus');
  await _tap(tester, 'admin.resultSheet.away.plus');
}

const String _confirm = 'admin.resultSheet.confirm';

void main() {
  testWidgets('nothing is sent until both scores are picked', (tester) async {
    final List<String> writes = await _open(tester);

    expect(find.text('حدّد أهداف الفريقين'), findsOneWidget);
    await _tap(tester, _confirm);
    await _tap(tester, 'admin.resultSheet.home.plus');
    await _tap(tester, _confirm);
    expect(writes, isEmpty);
  });

  testWidgets('one button records, scores and posts, then closes', (
    tester,
  ) async {
    final List<String> writes = await _open(tester);
    await _pickOneNil(tester);

    expect(find.text('اعتمد 1-0'), findsOneWidget);
    expect(find.text('Arsenal 1، Chelsea 0'), findsOneWidget);
    await _tap(tester, _confirm);

    expect(writes, <String>[
      'PUT /fixtures/f-wait/result',
      'POST /fixtures/f-wait/score',
      'POST /fixtures/f-wait/ledger',
    ]);
    expect(find.byKey(const Key(_confirm)), findsNothing);
    expect(find.text('اعتُمدت النتيجة: Arsenal 1، Chelsea 0'), findsOneWidget);
  });

  testWidgets('a refusal shows inside the sheet and nothing else is sent', (
    tester,
  ) async {
    final List<String> writes = await _open(
      tester,
      refuse: 'PUT /fixtures/f-wait/result',
    );
    await _pickOneNil(tester);
    await _tap(tester, _confirm);

    expect(writes, <String>['PUT /fixtures/f-wait/result']);
    expect(find.byKey(const Key(_confirm)), findsOneWidget);
    expect(find.byKey(const Key('admin.resultSheet.resume')), findsNothing);
  });

  testWidgets('a stop after the save is named and the button finishes', (
    tester,
  ) async {
    final List<String> writes = await _open(
      tester,
      refuse: 'POST /fixtures/f-wait/ledger',
    );
    await _pickOneNil(tester);
    await _tap(tester, _confirm);

    expect(find.byKey(const Key('admin.resultSheet.resume')), findsOneWidget);
    await _tap(tester, _confirm);
    expect(writes.length, 6);
    expect(find.byKey(const Key(_confirm)), findsNothing);
  });

  testWidgets('on a phone at double text size the sheet fits', (tester) async {
    await _open(tester, size: const Size(360, 800), textScale: 2);
    await _pickOneNil(tester);

    expect(find.byKey(const Key(_confirm)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
