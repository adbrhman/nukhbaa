// NKrdm06a
/// The month's share card through the dialog the screen opens
/// ([showInsightsShare]), under the app's theme: what the card shows, what
/// reaches the share sheet, and large text on a narrow phone.
library;

import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/config/web_links.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/core/ui/share_picture.dart';
import 'package:mobile/features/gamification/insights_share.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:share_plus/share_plus.dart';

final InsightsDto _insights = InsightsDto.fromJson(<String, Object?>{
  'schema_version': 1,
  'month': <String, Object?>{
    'decided': 8,
    'correct': 5,
    'exact': 2,
    'percent': 62,
  },
  'community_percent': 41,
  'leagues': <Object?>[],
  'longest_correct_run': 3,
  'weeks': <Object?>[],
});

Future<void> _open(WidgetTester tester, {ShareSheet? share}) async {
  // A 360 px wide phone.
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      locale: const Locale('ar'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            key: const Key('open'),
            onPressed: () =>
                unawaited(showInsightsShare(context, _insights, share: share)),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('open')));
  await tester.pumpAndSettle();
}

String _textOf(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data ?? '';

void main() {
  final AppLocalizations ar = lookupAppLocalizations(const Locale('ar'));

  testWidgets('the card shows the month and not the community', (tester) async {
    final handle = tester.ensureSemantics();
    try {
      await _open(tester);

      expect(_textOf(tester, 'insightsShare.percent'), '62%');
      expect(_textOf(tester, 'insightsShare.line'), ar.shareAccuracyLine(5, 8));
      expect(
        find.bySemanticsLabel('${ar.shareAccuracyExactLabel}: 2'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('${ar.shareAccuracyRunLabel}: 3'),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('insightsShare.card')),
          matching: find.textContaining('41'),
        ),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('insightsShare.close')));
      await tester.pumpAndSettle();
      expect(find.byType(InsightsShareCard), findsNothing);
    } finally {
      handle.dispose();
    }
  });

  testWidgets('the drawn card goes to the sheet with the link', (tester) async {
    final List<ShareParams> sent = <ShareParams>[];
    await _open(
      tester,
      share: (ShareParams params) async {
        sent.add(params);
        return null;
      },
    );

    await tester.tap(find.byKey(const Key('insightsShare.share')));
    for (int i = 0; i < 20 && sent.isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }

    expect(sent, hasLength(1));
    expect(
      sent.single.text,
      '${ar.shareAccuracyMessage(62)}\n${ar.shareHitJoin(appSiteLink())}',
    );
    expect(sent.single.files, hasLength(1));
    expect(sent.single.fileNameOverrides, <String>['nukhba-accuracy.png']);
  });

  testWidgets('large text on a narrow phone does not overflow', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _open(tester);

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('insightsShare.share')), findsOneWidget);
  });
}
