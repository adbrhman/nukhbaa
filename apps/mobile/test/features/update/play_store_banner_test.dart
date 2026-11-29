/// The Google Play banner for Android web players, through the real host: shown
/// on top of every page in an Android browser, opens the store listing from the
/// tap (straight to the Play app), hides for an hour and a half on the cross and comes back on its own, and is never
/// shown elsewhere, nor outside the countries Google Play serves. "I have the
/// app" hides it for seven days.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/update/play_store_banner.dart';

class _FirstPage extends StatelessWidget {
  const _FirstPage();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: TextButton(
          key: const Key('go'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('second')),
            ),
          ),
          child: const Text('first'),
        ),
      ),
    );
  }
}

Future<List<String>> _pump(
  WidgetTester tester, {
  bool android = true,
  bool region = true,
  PlayBannerSnoozeStore? snooze,
  bool installed = false,
}) async {
  final List<String> opened = <String>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        androidBrowserProvider.overrideWithValue(android),
        playStoreRegionProvider.overrideWithValue(region),
        playAppInstalledProvider.overrideWithValue(
          (String appId) async => installed && appId == 'app.nukhbaa',
        ),
        playBannerSnoozeStoreProvider.overrideWithValue(
          snooze ?? InMemoryPlayBannerSnoozeStore(),
        ),
        playStoreOpenerProvider.overrideWithValue((String appId) {
          opened.add(appId);
        }),
      ],
      child: MaterialApp(
        builder: (BuildContext context, Widget? child) =>
            PlayStoreBannerHost(child: child ?? const SizedBox.shrink()),
        home: const _FirstPage(),
      ),
    ),
  );
  await tester.pump();
  return opened;
}

void main() {
  testWidgets('shows in an Android browser', (tester) async {
    await _pump(tester);
    expect(find.byKey(const Key('playBanner')), findsOneWidget);
    expect(find.text('first'), findsOneWidget);
  });

  testWidgets('is hidden off Android browsers', (tester) async {
    await _pump(tester, android: false);
    expect(find.byKey(const Key('playBanner')), findsNothing);
    expect(find.text('first'), findsOneWidget);
  });

  testWidgets('is hidden outside the countries Google Play serves', (
    tester,
  ) async {
    await _pump(tester, region: false);
    expect(find.byKey(const Key('playBanner')), findsNothing);
    expect(find.text('first'), findsOneWidget);
  });

  testWidgets('stays on top of every page', (tester) async {
    await _pump(tester);
    await tester.tap(find.byKey(const Key('go')));
    await tester.pumpAndSettle();
    expect(find.text('second'), findsOneWidget);
    expect(find.byKey(const Key('playBanner')), findsOneWidget);
  });

  testWidgets('the tap opens the Play app on this app', (tester) async {
    final List<String> opened = await _pump(tester);
    await tester.tap(find.byKey(const Key('playBanner.open')));
    await tester.pump();
    expect(opened, <String>['app.nukhbaa']);
  });

  testWidgets('the cross hides it and remembers the moment', (tester) async {
    final InMemoryPlayBannerSnoozeStore snooze =
        InMemoryPlayBannerSnoozeStore();
    await _pump(tester, snooze: snooze);
    await tester.tap(find.byKey(const Key('playBanner.close')));
    await tester.pump();
    expect(find.byKey(const Key('playBanner')), findsNothing);
    expect(snooze.at, isNotNull);
  });

  testWidgets('comes back an hour and a half after the cross, app left open', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.byKey(const Key('playBanner.close')));
    await tester.pump();
    await tester.pump(const Duration(minutes: 89));
    expect(find.byKey(const Key('playBanner')), findsNothing);
    await tester.pump(const Duration(minutes: 2));
    expect(find.byKey(const Key('playBanner')), findsOneWidget);
  });

  testWidgets(
    'stays hidden within the hour and a half and returns when it ends',
    (tester) async {
      await _pump(
        tester,
        snooze: InMemoryPlayBannerSnoozeStore(
          DateTime.now().toUtc().subtract(const Duration(minutes: 20)),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('playBanner')), findsNothing);
      await tester.pump(const Duration(minutes: 71));
      expect(find.byKey(const Key('playBanner')), findsOneWidget);
    },
  );

  testWidgets('I have the app hides it and remembers the moment', (
    tester,
  ) async {
    final InMemoryPlayBannerSnoozeStore snooze =
        InMemoryPlayBannerSnoozeStore();
    await _pump(tester, snooze: snooze);
    await tester.tap(find.byKey(const Key('playBanner.haveApp')));
    await tester.pump();
    expect(find.byKey(const Key('playBanner')), findsNothing);
    expect(snooze.haveAppAt, isNotNull);
    await tester.pump(const Duration(hours: 5));
    expect(find.byKey(const Key('playBanner')), findsNothing);
  });

  testWidgets('stays hidden within seven days of I have the app', (
    tester,
  ) async {
    await _pump(
      tester,
      snooze: InMemoryPlayBannerSnoozeStore(
        null,
        DateTime.now().toUtc().subtract(const Duration(days: 3)),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('playBanner')), findsNothing);
  });

  testWidgets('comes back seven days after I have the app', (tester) async {
    await _pump(
      tester,
      snooze: InMemoryPlayBannerSnoozeStore(
        null,
        DateTime.now().toUtc().subtract(const Duration(days: 8)),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('playBanner')), findsOneWidget);
  });

  testWidgets('is hidden when the browser says the app is installed', (
    tester,
  ) async {
    await _pump(tester, installed: true);
    await tester.pump();
    expect(find.byKey(const Key('playBanner')), findsNothing);
    expect(find.text('first'), findsOneWidget);
  });

  testWidgets('shows when the browser says the app is not installed', (
    tester,
  ) async {
    await _pump(tester);
    await tester.pump();
    expect(find.byKey(const Key('playBanner')), findsOneWidget);
  });

  testWidgets('shows when it was closed over an hour and a half ago', (
    tester,
  ) async {
    await _pump(
      tester,
      snooze: InMemoryPlayBannerSnoozeStore(
        DateTime.now().toUtc().subtract(const Duration(minutes: 91)),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('playBanner')), findsOneWidget);
  });
}
