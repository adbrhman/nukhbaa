/// The home page's Google Play card for Android web players, through the real
/// card: shown in an Android browser, opens the store listing from the tap,
/// hides for two weeks on "later", and is never shown elsewhere.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/update/play_store_card.dart';
import 'package:mobile/features/update/update_gate.dart';

Future<List<Uri>> _pump(
  WidgetTester tester, {
  bool android = true,
  PlayCardLaterStore? later,
}) async {
  final List<Uri> opened = <Uri>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        androidBrowserProvider.overrideWithValue(android),
        playCardLaterStoreProvider.overrideWithValue(
          later ?? InMemoryPlayCardLaterStore(),
        ),
        storeOpenerProvider.overrideWithValue((Uri uri) async {
          opened.add(uri);
        }),
      ],
      child: const MaterialApp(home: Scaffold(body: PlayStoreCard())),
    ),
  );
  await tester.pump();
  return opened;
}

void main() {
  testWidgets('shows in an Android browser', (tester) async {
    await _pump(tester);
    expect(find.byKey(const Key('home.playStore')), findsOneWidget);
  });

  testWidgets('is hidden off Android browsers', (tester) async {
    await _pump(tester, android: false);
    expect(find.byKey(const Key('home.playStore')), findsNothing);
  });

  testWidgets('the tap opens the Play listing', (tester) async {
    final List<Uri> opened = await _pump(tester);
    await tester.tap(find.byKey(const Key('home.playStore.open')));
    await tester.pump();
    expect(opened, <Uri>[Uri.parse(playStoreListing)]);
  });

  testWidgets('later hides it and remembers the moment', (tester) async {
    final InMemoryPlayCardLaterStore later = InMemoryPlayCardLaterStore();
    await _pump(tester, later: later);
    await tester.tap(find.byKey(const Key('home.playStore.later')));
    await tester.pump();
    expect(find.byKey(const Key('home.playStore')), findsNothing);
    expect(later.at, isNotNull);
  });

  testWidgets('stays hidden within two weeks of later', (tester) async {
    await _pump(
      tester,
      later: InMemoryPlayCardLaterStore(
        DateTime.now().toUtc().subtract(const Duration(days: 3)),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('home.playStore')), findsNothing);
  });

  testWidgets('comes back after two weeks', (tester) async {
    await _pump(
      tester,
      later: InMemoryPlayCardLaterStore(
        DateTime.now().toUtc().subtract(const Duration(days: 15)),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('home.playStore')), findsOneWidget);
  });
}
