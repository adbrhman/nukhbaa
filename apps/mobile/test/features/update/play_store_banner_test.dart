/// The Google Play banner for Android web players, through the real host: shown
/// on top of every page in an Android browser, opens the store listing from the
/// tap, hides for an hour on the cross and comes back on its own, and is never
/// shown elsewhere.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/update/play_store_banner.dart';
import 'package:mobile/features/update/update_gate.dart';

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

Future<List<Uri>> _pump(
  WidgetTester tester, {
  bool android = true,
  PlayBannerSnoozeStore? snooze,
}) async {
  final List<Uri> opened = <Uri>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        androidBrowserProvider.overrideWithValue(android),
        playBannerSnoozeStoreProvider.overrideWithValue(
          snooze ?? InMemoryPlayBannerSnoozeStore(),
        ),
        storeOpenerProvider.overrideWithValue((Uri uri) async {
          opened.add(uri);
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

  testWidgets('stays on top of every page', (tester) async {
    await _pump(tester);
    await tester.tap(find.byKey(const Key('go')));
    await tester.pumpAndSettle();
    expect(find.text('second'), findsOneWidget);
    expect(find.byKey(const Key('playBanner')), findsOneWidget);
  });

  testWidgets('the tap opens the Play listing', (tester) async {
    final List<Uri> opened = await _pump(tester);
    await tester.tap(find.byKey(const Key('playBanner.open')));
    await tester.pump();
    expect(opened, <Uri>[Uri.parse(playStoreListing)]);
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

  testWidgets('comes back an hour after the cross, app left open', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.byKey(const Key('playBanner.close')));
    await tester.pump();
    await tester.pump(const Duration(minutes: 59));
    expect(find.byKey(const Key('playBanner')), findsNothing);
    await tester.pump(const Duration(minutes: 2));
    expect(find.byKey(const Key('playBanner')), findsOneWidget);
  });

  testWidgets('stays hidden within the hour and returns when it ends', (
    tester,
  ) async {
    await _pump(
      tester,
      snooze: InMemoryPlayBannerSnoozeStore(
        DateTime.now().toUtc().subtract(const Duration(minutes: 20)),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('playBanner')), findsNothing);
    await tester.pump(const Duration(minutes: 41));
    expect(find.byKey(const Key('playBanner')), findsOneWidget);
  });

  testWidgets('shows when it was closed over an hour ago', (tester) async {
    await _pump(
      tester,
      snooze: InMemoryPlayBannerSnoozeStore(
        DateTime.now().toUtc().subtract(const Duration(minutes: 61)),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('playBanner')), findsOneWidget);
  });
}
