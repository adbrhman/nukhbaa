/// The Google Play minimum on the admin's "app version" card (script 253,
/// migration 0206; the reason, sec02) through the real `AppApi` and
/// `AdminApi` over a faked socket: the admin types the versionCode live in
/// Play (Arabic digits too) and why, an empty number clears it, a number
/// below 1 or a missing reason is refused before anything is sent, and the
/// APK minimum is never touched.
library;

import 'dart:convert';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
// NKadm03cb_60
import 'package:mobile/core/ui/app_button.dart';
import 'package:mobile/features/admin/widgets/admin_confirm_sheet.dart';
import 'package:mobile/features/admin/widgets/app_release_card.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/admin_harness.dart';
import '../../support/auth_harness.dart' show okMe;

/// The server: release 214, the APK minimum 214, and the Play minimum the
/// admin stores.
final class _Server {
  int? playMinimum;
  final List<Map<String, Object?>> playPuts = <Map<String, Object?>>[];
  int apkPuts = 0;

  // NKSEC10B_02
  /// Whether `GET /me` answers an owner seat (the Play row is theirs alone).
  bool owner = true;

  Future<http.Response> handle(http.Request request) async {
    if (request.url.path == '/me') {
      return okMe(
        AuthenticatedUserDto(
          userId: 'u-owner-id',
          role: 'admin',
          status: 'active',
          isOwner: owner,
        ),
      );
    }
    if (request.url.path == '/app/latest-build') {
      return okJsonObject(<String, Object?>{
        'schema_version': 2,
        'published_at': '2026-11-10T03:00:00Z',
        'apk_url': 'https://example.com/nukhbaa-arm64-v8a-bbbbbbb.apk',
        'build_number': 214,
        'min_supported_build': 214,
        'min_supported_play_build': ?playMinimum,
      });
    }
    if (request.url.path == '/admin/app/min-build') {
      apkPuts++;
      return http.Response('not expected', 500);
    }
    if (request.url.path == '/admin/app/min-play-build') {
      final Map<String, Object?> body =
          jsonDecode(request.body) as Map<String, Object?>;
      playPuts.add(body);
      playMinimum = body['build_number'] as int?;
      return okJsonObject(<String, Object?>{
        'schema_version': 1,
        'min_supported_play_build': playMinimum,
      });
    }
    return http.Response('not found', 404);
  }
}

Future<void> _open(WidgetTester tester, _Server server) async {
  final AdminHarness harness = buildAdminHarness(server.handle);
  addTearDown(harness.dispose);
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      child: MaterialApp(
        home: const Scaffold(
          body: SingleChildScrollView(child: AppReleaseCard()),
        ),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String? _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data;

// NKSEC02E_05
// NKadm03cb_61
/// Types the number, then the reason on the sheet that follows, and confirms
/// the way that sheet asks: held when the floor rises.
Future<void> _type(
  WidgetTester tester,
  String typed, {
  String reason = 'a bad release',
  bool held = true,
}) async {
  await _number(tester, typed);
  await tester.enterText(find.byKey(const Key('admin.confirm.reason')), reason);
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(const Key('admin.confirm.ok')));
  await tester.pumpAndSettle();
  if (!held) {
    await tester.tap(find.byKey(const Key('admin.confirm.ok')));
    await tester.pumpAndSettle();
    return;
  }
  final TestGesture gesture = await tester.startGesture(
    tester.getCenter(find.byKey(const Key('admin.confirm.ok'))),
  );
  await tester.pump(const Duration(milliseconds: 150));
  await tester.pump();
  await tester.pump(adminHoldDuration + const Duration(milliseconds: 100));
  await gesture.up();
  await tester.pumpAndSettle();
}

/// The first step alone: the number sheet, up to «متابعة».
Future<void> _number(WidgetTester tester, String typed) async {
  await tester.ensureVisible(find.byKey(const Key('admin.appRelease.playSet')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('admin.appRelease.playSet')));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('admin.appRelease.playSheet')), findsOneWidget);
  await tester.enterText(
    find.byKey(const Key('admin.appRelease.playInput')),
    typed,
  );
  await tester.ensureVisible(
    find.byKey(const Key('admin.appRelease.playNext')),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('admin.appRelease.playNext')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the admin types the Play minimum and why; APK untouched', (
    tester,
  ) async {
    final _Server server = _Server();
    await _open(tester, server);

    expect(
      _text(tester, 'admin.appRelease.playMinimum'),
      'نسخة Google Play: لا حد أدنى',
    );
    expect(_text(tester, 'admin.appRelease.minimum'), 'الحد الأدنى: رقم 214');

    await _type(tester, ' 845 ', reason: '  a bad release  ');

    expect(server.playPuts, <Map<String, Object?>>[
      <String, Object?>{'build_number': 845, 'reason': 'a bad release'},
    ]);
    expect(server.apkPuts, 0);
    expect(
      _text(tester, 'admin.appRelease.playMinimum'),
      'نسخة Google Play: الحد الأدنى رقم 845',
    );
    expect(_text(tester, 'admin.appRelease.minimum'), 'الحد الأدنى: رقم 214');
  });

  testWidgets('Arabic digits are read as the number', (tester) async {
    final _Server server = _Server();
    await _open(tester, server);

    await _type(tester, '٨٤٥');

    expect(server.playPuts, <Map<String, Object?>>[
      <String, Object?>{'build_number': 845, 'reason': 'a bad release'},
    ]);
  });

  testWidgets('an empty number clears it, with its reason', (tester) async {
    final _Server server = _Server()..playMinimum = 845;
    await _open(tester, server);

    // NKadm03cb_62: lifting the floor is not held.
    await _type(tester, '', reason: 'lifted', held: false);

    expect(server.playPuts, <Map<String, Object?>>[
      <String, Object?>{'build_number': null, 'reason': 'lifted'},
    ]);
    expect(
      _text(tester, 'admin.appRelease.playMinimum'),
      'نسخة Google Play: لا حد أدنى',
    );
  });

  testWidgets('zero or text is refused before anything is sent', (
    tester,
  ) async {
    final _Server server = _Server();
    await _open(tester, server);

    // NKadm03cb_63: refused before the confirmation is even asked.
    await _number(tester, '0');
    expect(find.byKey(const Key('admin.appRelease.error')), findsOneWidget);
    expect(find.byKey(const Key('admin.confirm.ok')), findsNothing);
    await _number(tester, 'abc');

    expect(server.playPuts, isEmpty);
    expect(find.byKey(const Key('admin.appRelease.error')), findsOneWidget);
  });

  testWidgets('a missing or blank reason cannot be confirmed', (tester) async {
    final _Server server = _Server()..playMinimum = 845;
    await _open(tester, server);

    // NKadm03cb_64: a lower number is confirmed by a plain button.
    await _number(tester, '844');
    AppButton confirm() =>
        tester.widget<AppButton>(find.byKey(const Key('admin.confirm.ok')));
    expect(confirm().onPressed, isNull);
    await tester.enterText(
      find.byKey(const Key('admin.confirm.reason')),
      '   ',
    );
    await tester.pumpAndSettle();
    expect(confirm().onPressed, isNull);

    expect(server.playPuts, isEmpty);
  });

  testWidgets('cancelling sends nothing', (tester) async {
    final _Server server = _Server();
    await _open(tester, server);

    await tester.ensureVisible(
      find.byKey(const Key('admin.appRelease.playSet')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin.appRelease.playSet')));
    await tester.pumpAndSettle();
    // NKadm03cb_65
    await tester.ensureVisible(
      find.byKey(const Key('admin.appRelease.playCancel')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin.appRelease.playCancel')));
    await tester.pumpAndSettle();

    expect(server.playPuts, isEmpty);
  });

  // NKSEC10B_03
  testWidgets('an admin with no owner seat sees no Play row; APK stays', (
    tester,
  ) async {
    final _Server server = _Server()..owner = false;
    await _open(tester, server);

    expect(find.byKey(const Key('admin.appRelease.playMinimum')), findsNothing);
    expect(find.byKey(const Key('admin.appRelease.playSet')), findsNothing);
    expect(find.byKey(const Key('admin.appRelease.latest')), findsOneWidget);
    expect(find.byKey(const Key('admin.appRelease.raise')), findsOneWidget);
    expect(server.playPuts, isEmpty);
  });
}
