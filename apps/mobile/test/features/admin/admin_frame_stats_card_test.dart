/// The admin dashboard's smoothness card, through the real
/// [AdminFrameStatsCard] and [adminFrameStatsProvider]: the share of slow
/// frames leads, coloured by verdict; each build gets a line; an empty
/// week says so instead of showing zeros; a figure keeps its order inside
/// an Arabic sentence, and a build or device name sits clear of the figures.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/design/app_tokens.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/admin/admin_providers.dart';
import 'package:mobile/features/admin/widgets/admin_frame_stats_card.dart';

FrameTotalsDto _totals(
  String? build, {
  required int frames,
  required int slow,
  String? platform,
  int reports = 4,
  int users = 3,
}) => FrameTotalsDto(
  build: build,
  platform: platform,
  reports: reports,
  users: users,
  frames: frames,
  slowFrames: slow,
  frozenFrames: 3,
  worstFrameMs: 1500,
  lastReportedAt: '2026-09-24T09:00:00.000Z',
);

Future<void> _pump(WidgetTester tester, AdminFrameStatsDto stats) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [adminFrameStatsProvider.overrideWith((ref) async => stats)],
      child: MaterialApp(
        theme: AppTheme.dark,
        home: const Scaffold(body: AdminFrameStatsCard()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// A figure as the card writes it: inside a left-to-right isolate.
String _iso(String text) => '\u2066$text\u2069';

void main() {
  testWidgets('leads with the slow share, one line per build', (tester) async {
    await _pump(
      tester,
      AdminFrameStatsDto(
        windowDays: 7,
        overall: _totals(null, frames: 8000, slow: 200),
        builds: [
          _totals('new1234', frames: 5000, slow: 50),
          _totals('old1234', frames: 3000, slow: 600),
        ],
        devices: const [
          DeviceTotalsDto(
            deviceModel: 'samsung SM-A105F',
            reports: 9,
            users: 4,
            frames: 9000,
            slowFrames: 1800,
            frozenFrames: 2,
          ),
        ],
      ),
    );

    final Text lead = tester.widget<Text>(
      find.byKey(const Key('admin.frameStats.slow')),
    );
    expect(lead.data, '${_iso('2.5%')} إطارات بطيئة');
    expect(lead.style?.color, AppTokens.dark.successText);
    expect(
      find.byKey(const Key('admin.frameStats.build.new1234')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('admin.frameStats.build.old1234')),
      findsOneWidget,
    );
    expect(
      find.text(_iso('20%')),
      findsNWidgets(2),
      reason: 'the old build (600 of 3000) and the device (1800 of 9000)',
    );
    final Finder device = find.byKey(
      const Key('admin.frameStats.device.samsung SM-A105F'),
    );
    expect(device, findsOneWidget);
    expect(
      find.descendant(of: device, matching: find.text('4 مستخدمين')),
      findsOneWidget,
    );
    expect(
      find.text('متجمّدة ${_iso('0.04%')} • أبطأ إطار ${_iso('1500 ms')}'),
      findsOneWidget,
      reason: '3 of 8000 frames frozen is 0.04%',
    );
    final Align label = tester.widget<Align>(
      find.ancestor(of: find.text('new1234'), matching: find.byType(Align)),
    );
    expect(label.alignment, AlignmentDirectional.centerStart);
  });

  testWidgets('one build on two platforms reads as two lines', (tester) async {
    await _pump(
      tester,
      AdminFrameStatsDto(
        windowDays: 7,
        overall: _totals(null, frames: 8000, slow: 830),
        builds: [
          _totals('abc1234', frames: 5000, slow: 800, platform: 'android'),
          _totals('abc1234', frames: 3000, slow: 30, platform: 'web'),
        ],
      ),
    );

    final Finder android = find.byKey(
      const Key('admin.frameStats.build.abc1234.android'),
    );
    final Finder web = find.byKey(
      const Key('admin.frameStats.build.abc1234.web'),
    );
    expect(android, findsOneWidget);
    expect(web, findsOneWidget);
    expect(
      find.descendant(of: android, matching: find.text('abc1234 · android')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: web, matching: find.text('abc1234 · web')),
      findsOneWidget,
    );
    final Text androidShare = tester.widget<Text>(
      find.descendant(of: android, matching: find.text(_iso('16%'))),
    );
    expect(
      androidShare.style?.color,
      AppTokens.dark.errorText,
      reason: '800 of 5000 frames is 16%: janky, on the phone alone',
    );
    expect(
      find.descendant(of: web, matching: find.text(_iso('1%'))),
      findsOneWidget,
      reason: 'the web line is its own, not averaged into the phone',
    );
  });

  testWidgets('a worse newer build is flagged, on its platform alone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FrameTotalsDto row(
      String build,
      String platform,
      int slow, {
      int reports = 12,
    }) => _totals(
      build,
      platform: platform,
      frames: 10000,
      slow: slow,
      reports: reports,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminFrameStatsProvider.overrideWith(
            (ref) async => AdminFrameStatsDto(
              windowDays: 7,
              overall: _totals(null, frames: 60000, slow: 3000),
              builds: [
                row('new1111', 'android', 900),
                row('new1111', 'web', 690),
                row('tiny222', 'android', 0, reports: 2),
                row('old3333', 'android', 400),
                row('old3333', 'web', 400),
              ],
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: child!,
            ),
          ),
          home: const Scaffold(body: AdminFrameStatsCard()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Finder alert = find.byKey(
      const Key('admin.frameStats.regression.android'),
    );
    expect(alert, findsOneWidget);
    expect(
      find.descendant(of: alert, matching: find.textContaining(_iso('9%'))),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: alert,
        matching: find.textContaining(_iso('old3333')),
      ),
      findsOneWidget,
      reason: 'the build with two sessions is passed over',
    );
    expect(
      find.byKey(const Key('admin.frameStats.regression.web')),
      findsNothing,
      reason: '2.9 points is under the threshold',
    );
  });

  testWidgets('a rise on too few sessions is not flagged', (tester) async {
    await _pump(
      tester,
      AdminFrameStatsDto(
        windowDays: 7,
        overall: _totals(null, frames: 10000, slow: 900),
        builds: [
          _totals('new1111', platform: 'android', frames: 5000, slow: 800),
          _totals(
            'old3333',
            platform: 'android',
            frames: 5000,
            slow: 100,
            reports: 20,
          ),
        ],
      ),
    );

    expect(
      find.byKey(const Key('admin.frameStats.regression.android')),
      findsNothing,
    );
  });

  testWidgets('an empty week says so', (tester) async {
    await _pump(
      tester,
      AdminFrameStatsDto(
        windowDays: 7,
        overall: _totals(null, frames: 0, slow: 0),
        builds: const [],
      ),
    );

    expect(find.byKey(const Key('admin.frameStats.empty')), findsOneWidget);
    expect(find.byKey(const Key('admin.frameStats.slow')), findsNothing);
  });
}
