/// Where the app release card sits (adm09b): in the notification page, for the
/// admin (the APK floor alone) and for the owner (with the Play floor), through
/// the real screen and session over a faked socket. The owner centre's own page
/// is held in owner_center_section_test.dart.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/admin/screens/sections/announcement_section.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/admin_harness.dart';
import '../../support/auth_harness.dart' show okMe;

Future<void> _open(WidgetTester tester, {required bool owner}) async {
  final AdminHarness harness = buildAdminHarness((http.Request request) async {
    if (request.url.path == '/me') {
      return okMe(
        AuthenticatedUserDto(
          userId: 'u-1',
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
      });
    }
    return okJsonObject(const <String, Object?>{});
  });
  addTearDown(harness.dispose);
  // Tall: the card sits below the form, and a list builds only what shows.
  tester.view.physicalSize = const Size(1080, 12000);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      child: MaterialApp(
        home: const Scaffold(body: AnnouncementSection()),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an admin sees the release card without the Play floor', (
    tester,
  ) async {
    await _open(tester, owner: false);

    expect(find.byKey(const Key('admin.appRelease')), findsOneWidget);
    // Loaded: the APK floor is drawn, so the Play row's absence means
    // something.
    expect(find.byKey(const Key('admin.appRelease.minimum')), findsOneWidget);
    expect(find.byKey(const Key('admin.appRelease.playSet')), findsNothing);
  });

  testWidgets('the owner sees the same card there, with the Play floor', (
    tester,
  ) async {
    await _open(tester, owner: true);

    expect(find.byKey(const Key('admin.appRelease')), findsOneWidget);
    expect(find.byKey(const Key('admin.appRelease.minimum')), findsOneWidget);
    expect(find.byKey(const Key('admin.appRelease.playSet')), findsOneWidget);
  });
}
