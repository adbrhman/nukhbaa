/// The monthly competitions (adm08) through the real reads and the real
/// command: the month to open is the one running in Riyadh, months are named
/// with their year, and a 360px phone at text x2 draws them.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/admin/screens/sections/admin_monthly_competitions_section.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/admin_harness.dart';
import '../../support/tap_targets.dart';

http.Response _json(Object? body) => http.Response(
  jsonEncode(body),
  200,
  headers: const {'content-type': 'application/json'},
);

Map<String, Object?> _competition(String id, String name) => <String, Object?>{
  'id': id,
  'name': name,
  'format': 'football_scoreline',
  'visibility': 'public',
};

Map<String, Object?> _january(String id, String competitionId) =>
    <String, Object?>{
      'id': id,
      'competition_id': competitionId,
      'label': '01/2027',
      'start_at': '2026-12-31T21:00:00Z',
      'end_at': '2027-01-31T21:00:00Z',
    };

/// `c-a` has no running month; `c-b` runs January 2027.
Future<http.Response> _handle(http.Request request) async {
  final String path = request.url.path;
  if (request.method == 'POST') return _json(_january('s-a', 'c-a'));
  if (path == '/competitions') {
    return _json(<Object?>[
      _competition('c-a', 'League A'),
      _competition('c-b', 'League B'),
    ]);
  }
  if (path == '/competitions/c-a/seasons/current') return _json(null);
  return _json(_january('s-b', 'c-b'));
}

Finder _start(String id) =>
    find.byKey(Key('admin.monthlyCompetitions.startSeasonButton.$id'));

/// The section at 01:00 on 1 January in Riyadh, still December in UTC.
Future<AdminHarness> _pump(WidgetTester tester, {double scale = 1}) async {
  tester.view.physicalSize = const Size(360, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final AdminHarness harness = buildAdminHarness(_handle);
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      retry: (retryCount, error) => null,
      child: MaterialApp(
        locale: const Locale('ar'),
        theme: AppTheme.dark,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: AdminMonthlyCompetitionsSection(
            now: () => DateTime.utc(2026, 12, 31, 22),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await expectTapTargets(tester); // NKadm09d
  return harness;
}

void main() {
  testWidgets('the month to open is the one running in Riyadh, by name', (
    tester,
  ) async {
    final AdminHarness harness = await _pump(tester);

    expect(
      find.descendant(
        of: _start('c-a'),
        matching: find.text('بدء موسم يناير 2027'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: _start('c-b'),
        matching: find.text('بدء موسم فبراير 2027'),
      ),
      findsOneWidget,
    );
    expect(find.text('يناير 2027'), findsOneWidget);
    expect(find.textContaining('/2027'), findsNothing);

    await tester.tap(_start('c-a'));
    await tester.pumpAndSettle();

    final http.Request sent = harness.captured
        .map((CapturedRequest c) => c.request)
        .singleWhere((http.Request r) => r.method == 'POST');
    expect(sent.url.path, '/competitions/c-a/seasons');
    expect(jsonDecode(sent.body), <String, Object?>{'year': 2027, 'month': 1});
  });

  testWidgets('a 360px phone with text x2 draws without overflow', (
    tester,
  ) async {
    await _pump(tester, scale: 2);

    expect(find.text('يناير 2027'), findsOneWidget);
    expect(_start('c-b'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
