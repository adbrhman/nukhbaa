/// The home page's emergency bar and «يحتاج تدخلك» (adm04a), through the real
/// section with the real theme; the providers are overridden.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/admin/admin_providers.dart';
import 'package:mobile/features/admin/admin_sections.dart';
import 'package:mobile/features/admin/admin_support_providers.dart';
import 'package:mobile/features/admin/screens/sections/admin_home_section.dart';
import 'package:mobile/features/admin/screens/sections/owner_switches_section.dart';
import 'package:mobile/l10n/app_localizations.dart';
import '../../support/tap_targets.dart';

final DateTime _now = DateTime.utc(2026, 12, 25, 12);

final SeasonDto _ended = SeasonDto(
  id: 's-11',
  competitionId: 'c-1',
  label: '11/2026',
  startAt: DateTime.utc(2026, 10, 31, 21),
  endAt: DateTime.utc(2026, 11, 30, 21),
);

final CurrentMonthFixtureItemDto _awaiting = CurrentMonthFixtureItemDto(
  competitionId: 'c-1',
  competitionName: 'الدوري',
  seasonLabel: '12/2026',
  fixture: SeasonFixtureCardDto(
    seasonId: 's-12',
    fixtureId: 'f-1',
    homeTeam: 'Arsenal',
    awayTeam: 'Chelsea',
    kickoffAt: _now.subtract(const Duration(hours: 5)).toIso8601String(),
  ),
);

OwnerSwitchDto _switch(String key, {required bool on}) =>
    OwnerSwitchDto(key: key, isOn: on, changedAt: _now);

// NKadm04a_09
/// Opened sections, and whether the owner's mode was asked for.
typedef _Seen = ({List<AdminSection> opened, List<bool> askedMode});

Future<_Seen> _pump(
  WidgetTester tester, {
  bool owner = true,
  String mode = AppModeDto.normal,
  List<OwnerSwitchDto> switches = const <OwnerSwitchDto>[],
  bool switchesFail = false,
  int critical = 0,
  int support = 0,
  bool waiting = false,
  Size size = const Size(900, 6000),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final List<AdminSection> opened = <AdminSection>[];
  final List<bool> askedMode = <bool>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        adminDashboardProvider.overrideWith(
          (ref) async => AdminDashboardSnapshot(
            stats: const UserStatsDto(total: 0, active: 0, suspended: 0),
            auditLog: const AuditLogDto(entries: <AuditEntryDto>[]),
            competitions: const <CompetitionDto>[],
            currentMonthFixtures: <CurrentMonthFixtureItemDto>[
              if (waiting) _awaiting,
            ],
          ),
        ),
        adminOwnerSeatProvider.overrideWithValue(owner),
        ownerAppModeProvider.overrideWith((ref) async {
          askedMode.add(true);
          return AppModeDto(mode: mode, changedAt: _now);
        }),
        ownerSwitchesProvider.overrideWith((ref) async {
          // An Error, not an Exception: it is not retried.
          if (switchesFail) throw StateError('switches');
          return OwnerSwitchesDto(switches: switches);
        }),
        adminAttentionProvider.overrideWith(
          (ref) async => AdminAttention(criticalErrors: critical),
        ),
        adminSupportWaitingProvider.overrideWith((ref) async => support),
        adminMonthPulseProvider.overrideWith(
          (ref) async => AdminMonthPulse(
            current: null,
            board: null,
            uncrowned: <SeasonDto>[if (waiting) _ended],
          ),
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
          body: AdminHomeSection(onNavigate: opened.add, now: () => _now),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await expectTapTargets(tester); // NKadm09d
  return (opened: opened, askedMode: askedMode);
}

Finder _key(String key) => find.byKey(Key(key));

const String _bar = 'admin.dashboard.emergency';
const String _clear = 'admin.dashboard.attention.clear';

void main() {
  testWidgets('a closed app and stopped predictions show in the red bar', (
    tester,
  ) async {
    final _Seen seen = await _pump(
      tester,
      mode: AppModeDto.closed,
      switches: <OwnerSwitchDto>[_switch('predictions', on: false)],
    );

    expect(find.text('وضع التطبيق: مغلق'), findsOneWidget);
    expect(find.text('موقوف: حفظ التوقعات'), findsOneWidget);
    await tester.tap(_key(_bar));
    expect(seen.opened, <AdminSection>[AdminSection.owner]);
  });

  testWidgets('no bar when all is usual, or only a side switch is off', (
    tester,
  ) async {
    await _pump(
      tester,
      switches: <OwnerSwitchDto>[
        _switch('predictions', on: true),
        _switch('chat', on: false),
      ],
    );

    expect(_key(_bar), findsNothing);
    expect(_key(_clear), findsOneWidget);
  });

  testWidgets('another admin asks for nothing of the owner', (tester) async {
    final _Seen seen = await _pump(
      tester,
      owner: false,
      mode: AppModeDto.closed,
      critical: 5,
      support: 2,
    );

    expect(seen.askedMode, isEmpty);
    expect(_key(_bar), findsNothing);
    expect(_key('admin.dashboard.attention.errors'), findsNothing);
    await tester.tap(_key('admin.dashboard.attention.support'));
    expect(seen.opened, <AdminSection>[AdminSection.support]);
  });

  testWidgets('switches that failed to load are not read as all on', (
    tester,
  ) async {
    await _pump(tester, switchesFail: true);

    expect(find.text('تعذّر التحقق من المفاتيح'), findsOneWidget);
    expect(_key(_clear), findsNothing);
  });

  testWidgets('three rows by severity, the fourth behind «عرض الكل»', (
    tester,
  ) async {
    await _pump(tester, waiting: true, critical: 1, support: 2);

    final List<double> tops = <double>[
      for (final String id in <String>['results', 'errors', 'support'])
        tester.getTopLeft(_key('admin.dashboard.attention.$id')).dy,
    ];
    expect(tops, orderedEquals(<double>[...tops]..sort()));
    expect(_key('admin.dashboard.attention.crowning'), findsNothing);

    await tester.tap(find.text('عرض الكل (4)'));
    await tester.pumpAndSettle();
    expect(_key('admin.dashboard.attention.crowning'), findsOneWidget);
    expect(find.text('عرض أقل'), findsOneWidget);
  });

  testWidgets('on a phone at double text size the bar and rows fit', (
    tester,
  ) async {
    await _pump(
      tester,
      mode: AppModeDto.readOnly,
      switches: <OwnerSwitchDto>[
        _switch('predictions', on: false),
        _switch('crowning', on: false),
        _switch('week_crowning', on: false),
      ],
      waiting: true,
      critical: 120,
      support: 45,
      size: const Size(360, 6000),
      textScale: 2,
    );

    expect(_key(_bar), findsOneWidget);
    expect(_key('admin.dashboard.attention.more'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
