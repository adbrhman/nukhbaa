/// A player's page (adm06ba): his points log with no second search, the
/// message to him, a refusal kept in the sheet, and 360px at text x2.
library;

import 'dart:convert';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/admin/screens/admin_players_page.dart';
import 'package:mobile/features/admin/screens/sections/ledger_lookup_section.dart';
// NKadm06bb_t4
import 'package:mobile/features/admin/screens/sections/user_sanction_section.dart';
import 'package:mobile/features/admin/widgets/admin_message_sheet.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/admin_harness.dart';
import '../../support/tap_targets.dart';

// NKadm06ba_test
const String _id = '22222222-2222-4222-8222-222222222222';
const String _messages = '/admin/support/players/$_id/messages';
const Map<String, Object?> _user = <String, Object?>{
  'schema_version': 1,
  'id': _id,
  'email': 'semo@t.io',
  'display_name': 'Semo',
  'status': 'active',
};

Future<http.Response> _handle(
  http.Request request, {
  required bool refuse,
}) async {
  switch (request.url.path) {
    case '/admin/users':
      return okJsonObject(<String, Object?>{
        'schema_version': 1,
        'users': <Object?>[_user],
      });
    // NKadm06bb_t6
    case '/admin/users/$_id/fixture-predictions':
      return okJsonObject(<String, Object?>{
        'schema_version': 1,
        'user': _user,
        'prediction_count': 0,
        'exact_count': 0,
        'correct_double_count': 0,
        'total_points': 0,
        'predictions': <Object?>[],
        'sealed_count': 2,
      });
    case '/months':
      return okJsonArray(<Map<String, Object?>>[
        <String, Object?>{
          'id': 'm-10',
          'competition_id': 'c-1',
          'label': '10/2026',
          'start_at': '2026-09-30T21:00:00Z',
          'end_at': '2026-10-31T21:00:00Z',
        },
      ]);
    case '/admin/users/$_id/points':
      return okJsonObject(<String, Object?>{
        'schema_version': 1,
        'played': true,
        'month_points': 3,
        'streak_bonus': 0,
        'entries': <Object?>[],
      });
    case _messages:
      if (refuse) return errorEnvelope(403, 'test.refused', 'refused');
      return okJsonObject(<String, Object?>{
        'schema_version': 1,
        'id': 1,
        'sender': 'support',
        'body': 'hi',
        'created_at': '2026-12-25T10:00:00.000Z',
      });
  }
  return errorEnvelope(404, 'test.unrouted', request.url.path);
}

Future<AdminHarness> _pump(
  WidgetTester tester,
  Widget home, {
  bool refuse = false,
  double textScale = 1,
  // NKadm06bb_t5
  double height = 2400,
}) async {
  tester.view.physicalSize = Size(1080, height);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final AdminHarness harness = buildAdminHarness(
    (http.Request request) => _handle(request, refuse: refuse),
  );
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      retry: (retryCount, error) => null,
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(body: home),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await expectTapTargets(tester); // NKadm09d
  return harness;
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<AdminHarness> _openProfile(
  WidgetTester tester, {
  bool refuse = false,
}) async {
  final AdminHarness harness = await _pump(
    tester,
    AdminPlayersPage(onOpen: (_) {}),
    refuse: refuse,
  );
  await tester.enterText(
    find.byKey(const Key('admin.users.predictionSearch.field')),
    'semo',
  );
  await _tap(tester, 'admin.users.predictionSearch.button');
  await _tap(tester, 'admin.users.predictionSearch.result.$_id');
  return harness;
}

Future<void> _pickMonth(WidgetTester tester) async {
  await _tap(tester, 'admin.fixtures.monthField.field');
  // An open menu item is tapped where it is.
  await tester.tap(
    find.byKey(const Key('admin.fixtures.monthField.m-10')).last,
  );
  await tester.pumpAndSettle();
}

List<CapturedRequest> _sent(AdminHarness harness) => <CapturedRequest>[
  for (final CapturedRequest c in harness.captured)
    if (c.request.url.path == _messages) c,
];

void main() {
  testWidgets('his points open with no second search', (tester) async {
    final AdminHarness harness = await _openProfile(tester);

    await _tap(tester, 'admin.users.ledgerRow');
    expect(find.byKey(const Key('admin.users.pointsPage')), findsOneWidget);
    expect(find.byKey(const Key('admin.ledger.searchField')), findsNothing);
    expect(find.byKey(const Key('admin.ledger.player')), findsOneWidget);

    await _pickMonth(tester);
    final Uri read = harness.captured
        .map((CapturedRequest c) => c.request.url)
        .lastWhere((Uri u) => u.path == '/admin/users/$_id/points');
    expect(read.queryParameters['season'], 'm-10');
    expect(find.text('نقاط الشهر: 3'), findsOneWidget);
  });

  testWidgets('a message goes to him from his page', (tester) async {
    final AdminHarness harness = await _openProfile(tester);

    await _tap(tester, 'admin.users.messageRow');
    // Nothing leaves while the field is empty.
    await _tap(tester, 'admin.message.send');
    expect(_sent(harness), isEmpty);

    await tester.enterText(
      find.byKey(const Key('admin.message.field')),
      '  مرحباً  ',
    );
    await tester.pumpAndSettle();
    await _tap(tester, 'admin.message.send');

    expect(jsonDecode(_sent(harness).single.request.body), <String, Object?>{
      'schema_version': 1,
      'body': 'مرحباً',
    });
    expect(find.byKey(const Key('admin.message.field')), findsNothing);
    expect(
      find.text('أُرسلت الرسالة إلى «Semo» في محادثة الدعم'),
      findsOneWidget,
    );
  });

  testWidgets('a refusal stays inside the sheet', (tester) async {
    await _openProfile(tester, refuse: true);

    await _tap(tester, 'admin.users.messageRow');
    await tester.enterText(
      find.byKey(const Key('admin.message.field')),
      'مرحباً',
    );
    await tester.pumpAndSettle();
    await _tap(tester, 'admin.message.send');

    expect(find.byKey(const Key('admin.message.error')), findsOneWidget);
    expect(find.byKey(const Key('admin.message.field')), findsOneWidget);
  });

  // NKadm06bb_t7
  testWidgets('his page at text x2 draws without overflow', (tester) async {
    await _pump(
      tester,
      UserSanctionSection(user: UserSummaryDto.fromJson(_user)),
      textScale: 2,
      height: 12000,
    );

    expect(find.byKey(const Key('admin.users.selectedName')), findsOneWidget);
    expect(
      find.byKey(const Key('admin.users.predictionSearch.sealed')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    await _tap(tester, 'admin.users.renameRow');
    expect(find.byKey(const Key('admin.users.nameField')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the message sheet at text x2 draws without overflow', (
    tester,
  ) async {
    await _pump(
      tester,
      Builder(
        builder: (BuildContext context) => TextButton(
          key: const Key('open'),
          onPressed: () => showAdminMessageSheet(
            context,
            playerId: _id,
            playerName: 'عبدالرحمن عبدالعزيز',
          ),
          child: const Text('open'),
        ),
      ),
      textScale: 2,
    );
    await _tap(tester, 'open');

    expect(find.byKey(const Key('admin.message.field')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the points log of one player at text x2 draws without '
      'overflow', (tester) async {
    await _pump(
      tester,
      LedgerLookupSection(player: UserSummaryDto.fromJson(_user)),
      textScale: 2,
    );
    await _pickMonth(tester);

    expect(find.byKey(const Key('admin.ledger.monthPoints')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
