/// The banner slot takes no space when the SDK did not start.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/ads/ad_banner_slot.dart';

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
}
