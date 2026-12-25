/// scr01: a pill label shrinks to fit its pill instead of being cut.
library;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/core/ui/segmented_pills.dart';
import 'package:mobile/features/h2h/h2h_texts.dart';

/// The app's own font: the test font draws every glyph a full em square, so
/// its widths are not a phone's.
Future<void> _loadAppFont() async {
  final FontLoader loader = FontLoader('IBMPlexSansArabic')
    ..addFont(rootBundle.load('assets/fonts/IBMPlexSansArabic-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/IBMPlexSansArabic-SemiBold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/IBMPlexSansArabic-Bold.ttf'));
  await loader.load();
}

void main() {
  setUpAll(_loadAppFont);

  for (final double scale in <double>[1.0, 1.3, 2.0]) {
    testWidgets('five labels are whole at 360px and text x$scale', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          builder: (BuildContext context, Widget? child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SegmentedPills(
                keyPrefix: 'pills',
                labels: h2hSectionLabels,
                selectedIndex: 3,
                onSelected: (int index) {},
              ),
            ),
          ),
        ),
      );
      for (int i = 0; i < h2hSectionLabels.length; i++) {
        final String label = h2hSectionLabels[i];
        final Finder pill = find.byKey(Key('pills.$i'));
        final Finder text = find.descendant(
          of: pill,
          matching: find.text(label),
        );
        final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(
          text,
        );
        expect(paragraph.didExceedMaxLines, isFalse, reason: label);
        expect(
          paragraph.size.width,
          greaterThanOrEqualTo(
            paragraph.getMaxIntrinsicWidth(double.infinity) - 0.5,
          ),
          reason: label,
        );
        expect(
          (paragraph.text as TextSpan).style!.fontSize,
          greaterThanOrEqualTo(12),
          reason: label,
        );
        // The text as painted, after the shrink, stays inside its pill.
        final Rect box = tester.getRect(pill);
        expect(tester.getTopLeft(text).dx, greaterThanOrEqualTo(box.left));
        expect(tester.getBottomRight(text).dx, lessThanOrEqualTo(box.right));
      }
      expect(tester.takeException(), isNull);
    });
  }
}
