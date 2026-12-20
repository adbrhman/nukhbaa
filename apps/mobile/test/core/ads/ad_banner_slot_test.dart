/// The banner slot takes no space when the SDK did not start.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/ads/ad_banner_slot.dart';
import 'package:mobile/core/ads/ads_consent.dart';

Widget _host(Future<bool> Function() start) => Directionality(
  textDirection: TextDirection.rtl,
  child: AdBannerSlot(start: start),
);

void main() {
  testWidgets('no SDK, no banner, no space', (WidgetTester tester) async {
    int starts = 0;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.rtl,
        child: AdBannerSlot(
          start: () async {
            starts++;
            return false;
          },
        ),
      ),
    );
    await tester.pump();
    expect(starts, 1);
    expect(
      find.descendant(
        of: find.byType(AdBannerSlot),
        matching: find.byType(ColoredBox),
      ),
      findsNothing,
    );
  });

  testWidgets('a late start makes the slot ask again', (
    WidgetTester tester,
  ) async {
    int starts = 0;
    await tester.pumpWidget(
      _host(() async {
        starts++;
        return false;
      }),
    );
    await tester.pump();
    expect(starts, 1);
    adsStartedLate.value++;
    await tester.pump();
    await tester.pump();
    expect(starts, 2);
  });

  testWidgets('a slot that is gone does not ask again', (
    WidgetTester tester,
  ) async {
    int starts = 0;
    await tester.pumpWidget(
      _host(() async {
        starts++;
        return false;
      }),
    );
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    adsStartedLate.value++;
    await tester.pump();
    expect(starts, 1);
  });

  testWidgets('a late start during the first ask is asked again after it', (
    WidgetTester tester,
  ) async {
    final Completer<bool> gate = Completer<bool>();
    int starts = 0;
    await tester.pumpWidget(
      _host(() {
        starts++;
        return starts == 1 ? gate.future : Future<bool>.value(false);
      }),
    );
    await tester.pump();
    adsStartedLate.value++;
    await tester.pump();
    expect(starts, 1, reason: 'the first ask is still running');
    gate.complete(false);
    await tester.pump();
    await tester.pump();
    expect(starts, 2);
  });
}
