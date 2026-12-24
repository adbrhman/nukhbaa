/// The admin confirm sheet (adm01b) through [showAdminConfirmSheet]: the
/// reason, the held press, the two-step way for a screen reader, and a
/// 360px phone at text x2 with the keyboard up.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/core/ui/app_button.dart';
import 'package:mobile/features/admin/widgets/admin_confirm_sheet.dart';

const Key _ok = Key('admin.confirm.ok');
const Key _cancel = Key('admin.confirm.cancel');
const Key _reason = Key('admin.confirm.reason');

/// Opens the sheet; the list stays empty while it is open.
Future<List<String?>> _open(
  WidgetTester tester, {
  bool askReason = false,
  bool hold = false,
  double scale = 1,
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final List<String?> results = <String?>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              results.add(
                await showAdminConfirmSheet(
                  context,
                  title: 'إيقاف حفظ التوقعات',
                  impact: 'يُرفض كل توقع جديد أو تعديل فورًا، للجميع.',
                  confirmLabel: 'أوقف',
                  askReason: askReason,
                  hold: hold,
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return results;
}

Future<void> _press(WidgetTester tester, Duration held) async {
  final TestGesture gesture = await tester.startGesture(
    tester.getCenter(find.byKey(_ok)),
  );
  await tester.pump(const Duration(milliseconds: 150));
  await tester.pump();
  await tester.pump(held);
  await gesture.up();
  await tester.pumpAndSettle();
}

VoidCallback _readerTap(WidgetTester tester) => tester
    .widget<Semantics>(
      find
          .descendant(of: find.byKey(_ok), matching: find.byType(Semantics))
          .first,
    )
    .properties
    .onTap!;

void main() {
  testWidgets('a plain confirm returns an empty reason', (tester) async {
    final List<String?> results = await _open(tester);

    expect(find.byKey(_reason), findsNothing);
    await tester.tap(find.byKey(_ok));
    await tester.pumpAndSettle();

    expect(results, <String?>['']);
  });

  testWidgets('cancel returns null', (tester) async {
    final List<String?> results = await _open(tester);

    await tester.tap(find.byKey(_cancel));
    await tester.pumpAndSettle();

    expect(results, <String?>[null]);
  });

  testWidgets('a required reason locks the button until typed', (tester) async {
    final List<String?> results = await _open(tester, askReason: true);

    expect(tester.widget<AppButton>(find.byKey(_ok)).onPressed, isNull);
    await tester.enterText(find.byKey(_reason), '  مراجعة النقاط  ');
    await tester.pump();
    await tester.tap(find.byKey(_ok));
    await tester.pumpAndSettle();

    expect(results, <String?>['مراجعة النقاط']);
  });

  testWidgets('a critical action needs the full hold', (tester) async {
    final List<String?> results = await _open(tester, hold: true);

    await tester.tap(find.byKey(_ok));
    await tester.pumpAndSettle();
    await _press(tester, const Duration(milliseconds: 800));
    expect(results, isEmpty);

    await _press(tester, const Duration(milliseconds: 1600));
    expect(results, <String?>['']);
  });

  testWidgets('removing animations does not shorten the hold', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final List<String?> results = await _open(tester, hold: true);

    await _press(tester, const Duration(milliseconds: 800));

    expect(results, isEmpty);
  });

  testWidgets('a screen reader confirms twice', (tester) async {
    final List<String?> results = await _open(tester, hold: true);

    _readerTap(tester)();
    await tester.pump();
    expect(find.text('تأكيد نهائي: أوقف'), findsOneWidget);
    expect(results, isEmpty);

    _readerTap(tester)();
    await tester.pumpAndSettle();
    expect(results, <String?>['']);
  });

  testWidgets('fits text x2 with the keyboard up', (tester) async {
    await _open(tester, askReason: true, hold: true, scale: 2);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(_cancel));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
