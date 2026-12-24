/// «الإدارة العامة للمالك» through the real hub (script 306): an admin with no
/// owner seat finds no trace of it, under the phone's bar, under the wide
/// layout's rail or by opening the section directly; the owner seat's own
/// tab lists it (the positive control, so the absences above are not just
/// an empty harness). The seat is known by the server's `is_owner` flag only.
library;

// NKadm02bb
// NKadm02c
import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/admin/admin_hub_screen.dart';
import 'package:mobile/features/admin/admin_providers.dart';
import 'package:mobile/features/admin/admin_sections.dart';
import 'package:mobile/features/admin/admin_support_providers.dart';
import 'package:mobile/features/admin/widgets/admin_tab_nav.dart';
import 'package:mobile/features/auth/session_controller.dart';
import 'package:mobile/features/competition/competition_providers.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';

// NK306_01
const String _ownerPage = 'الإدارة العامة للمالك';

const AuthenticatedUserDto _owner = AuthenticatedUserDto(
  userId: 'u-owner-id',
  role: 'admin',
  status: 'active',
  email: 'owner@example.com',
  isOwner: true,
);

const AuthenticatedUserDto _otherAdmin = AuthenticatedUserDto(
  userId: 'u-admin',
  role: 'admin',
  status: 'active',
  email: 'reviewer@example.com',
);

Future<http.Response> Function(http.Request) _serverFor(
  AuthenticatedUserDto me,
) {
  return (http.Request request) async => okMe(me);
}

Future<void> _open(
  WidgetTester tester,
  AuthenticatedUserDto me, {
  required Size size,
  AdminSection? initialSection,
  Future<http.Response> Function(http.Request)? server,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final AuthHarness harness = buildAuthHarness(
    server ?? _serverFor(me),
    seedToken: 'admin-jwt',
  );
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...harness.overrides,
        monthlySeasonsProvider.overrideWith((ref) async => const <SeasonDto>[]),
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
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: AdminHubScreen(initialSection: initialSection),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

// NK306B_02
/// [text] in the app bar, where the section's title is drawn.
Finder _inAppBar(String text) =>
    find.descendant(of: find.byType(AppBar), matching: find.text(text));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

const String _ownerRow = 'admin.tabMenu.section.owner';

void main() {
  const Size phone = Size(400, 800);
  const Size wide = Size(1200, 800);

  /// The last tab of an admin with no seat: «النظام», with no owner page.
  Future<void> expectNoOwnerTab(WidgetTester tester) async {
    expect(find.byKey(const Key('admin.tabs.owner')), findsNothing);
    await _tap(tester, 'admin.tabs.system');
    // The list is built: its first row is there.
    expect(
      find.byKey(const Key('admin.tabMenu.section.analytics')),
      findsOneWidget,
    );
    expect(find.byKey(const Key(_ownerRow)), findsNothing);
    expect(
      find.byKey(const Key('admin.tabMenu.section.errorLog')),
      findsNothing,
    );
    expect(find.text(_ownerPage), findsNothing);
  }

  testWidgets('a phone admin with no seat: no tab leads to the owner page', (
    tester,
  ) async {
    await _open(tester, _otherAdmin, size: phone);

    expect(find.byType(AdminBottomBar), findsOneWidget);
    await expectNoOwnerTab(tester);
  });

  testWidgets('a wide admin with no seat: the rail has no owner tab', (
    tester,
  ) async {
    await _open(tester, _otherAdmin, size: wide);

    expect(find.byType(AdminSideRail), findsOneWidget);
    await expectNoOwnerTab(tester);
  });

  testWidgets('opening the owner page directly lands on the home page', (
    tester,
  ) async {
    await _open(
      tester,
      _otherAdmin,
      size: phone,
      initialSection: AdminSection.owner,
    );

    expect(_inAppBar(_ownerPage), findsNothing);
    expect(find.byKey(const Key('admin.owner.none')), findsNothing);
    // NKadm03a_09: the center's rows.
    expect(find.byKey(const Key('admin.owner.center')), findsNothing);
    expect(find.text('وضع التطبيق'), findsNothing);
  });

  testWidgets('an owner seat withdrawn while its page shows sends the hub '
      'home, title and all', (tester) async {
    AuthenticatedUserDto current = _owner;
    await _open(
      tester,
      _owner,
      size: wide,
      server: (http.Request request) async => request.url.path.endsWith('/me')
          ? okMe(current)
          : http.Response(
              '{}',
              404,
              headers: const <String, String>{
                'content-type': 'application/json',
              },
            ),
    );
    await _tap(tester, 'admin.tabs.owner');
    await _tap(tester, _ownerRow);

    expect(_inAppBar(_ownerPage), findsOneWidget);
    expect(find.byKey(const Key('admin.owner.none')), findsNothing);

    current = _otherAdmin;
    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.byType(AdminHubScreen)),
    );
    await container
        .read(sessionControllerProvider.notifier)
        .signIn('admin-jwt');
    await tester.pumpAndSettle();

    expect(_inAppBar(_ownerPage), findsNothing);
    expect(find.byKey(const Key('admin.owner.none')), findsNothing);
    expect(find.byKey(const Key('admin.tabs.owner')), findsNothing);
    expect(find.byKey(const Key('admin.tabs.system')), findsOneWidget);
  });

  testWidgets('the owner seat\'s phone tab lists the owner page', (
    tester,
  ) async {
    await _open(tester, _owner, size: phone);
    await _tap(tester, 'admin.tabs.owner');

    expect(find.byKey(const Key(_ownerRow)), findsOneWidget);
    expect(find.text(_ownerPage), findsOneWidget);
  });

  testWidgets('the panel opens on the home page for the owner seat too', (
    tester,
  ) async {
    tester.view.physicalSize = phone;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final AuthHarness harness = buildAuthHarness(
      _serverFor(_owner),
      seedToken: 'admin-jwt',
    );
    addTearDown(harness.dispose);
    // Opened as the account page does: once the session is already read.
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
            (ref) async => const AdminMonthPulse(
              current: null,
              board: null,
              uncrowned: [],
            ),
          ),
          adminRetentionProvider.overrideWith(
            (ref) async => const AdminRetentionDto(
              today: '2026-09-28',
              weeks: [],
              cohorts: [],
            ),
          ),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Consumer(
            builder: (context, ref, _) {
              ref.watch(sessionControllerProvider);
              return Scaffold(
                body: TextButton(
                  key: const Key('open'),
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => const AdminHubScreen(),
                    ),
                  ),
                  child: const Text('open'),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, 'open');

    // The seat is known: its tab is there, and the page is still the home.
    expect(find.byKey(const Key('admin.tabs.owner')), findsOneWidget);
    expect(find.byKey(const Key('admin.dashboard.scroll')), findsOneWidget);
    expect(_inAppBar(_ownerPage), findsNothing);
  });

  testWidgets('the owner seat\'s wide tab lists the owner page', (
    tester,
  ) async {
    await _open(tester, _owner, size: wide);
    await _tap(tester, 'admin.tabs.owner');

    expect(find.byKey(const Key(_ownerRow)), findsOneWidget);
  });
}
