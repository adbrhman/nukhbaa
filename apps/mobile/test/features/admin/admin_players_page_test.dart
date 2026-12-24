/// The players page (adm06a): its rows, the unread count, the pages its rows
/// push, the list read again after a player's page, and 360px at text x2.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/admin/admin_sections.dart';
import 'package:mobile/features/admin/screens/admin_players_page.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';

const String _id = '22222222-2222-4222-8222-222222222222';

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: const {'content-type': 'application/json'},
);

final List<String> _paths = <String>[];

Future<http.Response> _handle(http.Request request) async {
  _paths.add(request.url.path);
  if (request.url.path == '/admin/users') {
    return _json({
      'schema_version': 1,
      'users': [
        {
          'schema_version': 1,
          'id': _id,
          'email': 'semo@t.io',
          'display_name': 'Semo',
          'status': 'active',
        },
      ],
    });
  }
  return okMe(sampleUser);
}

Future<List<AdminSection>> _open(
  WidgetTester tester, {
  Map<AdminSection, int> counts = const <AdminSection, int>{},
  double textScale = 1,
}) async {
  _paths.clear();
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final harness = buildAuthHarness(_handle, seedToken: 'admin-jwt');
  addTearDown(harness.dispose);
  final List<AdminSection> opened = <AdminSection>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      retry: (retryCount, error) => null,
      child: MaterialApp(
        locale: const Locale('ar'),
        home: Scaffold(
          body: AdminPlayersPage(counts: counts, onOpen: opened.add),
        ),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return opened;
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the unread count is said, and three rows open sections', (
    tester,
  ) async {
    final List<AdminSection> opened = await _open(
      tester,
      counts: const <AdminSection, int>{AdminSection.support: 3},
    );

    expect(find.text('غير المقروءة: 3'), findsOneWidget);
    await _tap(tester, 'admin.tabMenu.section.support');
    await _tap(tester, 'admin.tabMenu.section.announcements');
    await _tap(tester, 'admin.tabMenu.section.ledger');

    expect(opened, <AdminSection>[
      AdminSection.support,
      AdminSection.announcements,
      AdminSection.ledger,
    ]);
  });

  testWidgets('names, phones and new players open over the page', (
    tester,
  ) async {
    await _open(tester);

    for (final String name in <String>['names', 'devices', 'new']) {
      await _tap(tester, 'admin.players.row.$name');
      expect(find.byKey(Key('admin.players.page.$name')), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byKey(Key('admin.players.page.$name')), findsNothing);
    }
  });

  testWidgets('a found player opens his page; back reads the list again', (
    tester,
  ) async {
    await _open(tester);
    await tester.enterText(
      find.byKey(const Key('admin.users.predictionSearch.field')),
      'semo',
    );
    await _tap(tester, 'admin.users.predictionSearch.button');
    await _tap(tester, 'admin.users.predictionSearch.result.$_id');

    expect(find.byKey(const Key('admin.players.profile')), findsOneWidget);
    expect(find.byKey(const Key('admin.users.manageCard')), findsOneWidget);
    final int reads = _paths.where((String p) => p == '/admin/users').length;

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(_paths.where((String p) => p == '/admin/users').length, reads + 1);
  });

  testWidgets('a 360px phone with text x2 draws without overflow', (
    tester,
  ) async {
    await _open(
      tester,
      counts: const <AdminSection, int>{AdminSection.support: 120},
      textScale: 2,
    );

    expect(tester.takeException(), isNull);
    expect(find.text('99+'), findsOneWidget);
  });
}
