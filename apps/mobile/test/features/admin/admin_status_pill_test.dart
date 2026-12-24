/// The admin status pill (adm01a): a dot and the words, in both themes and
/// at text x2 on a 360px phone.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/design/app_tokens.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/admin/widgets/admin_ui_kit.dart';

Future<void> _pump(
  WidgetTester tester, {
  required bool on,
  required ThemeData theme,
  double scale = 1,
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
      home: Scaffold(
        body: Center(child: AdminStatusPill(on: on)),
      ),
    ),
  );
}

Color? _dot(WidgetTester tester) =>
    tester.widget<Icon>(find.byIcon(Icons.circle)).color;

void main() {
  testWidgets('on: a success dot and its word', (tester) async {
    await _pump(tester, on: true, theme: AppTheme.dark);

    expect(find.text('يعمل'), findsOneWidget);
    expect(find.text('موقوف'), findsNothing);
    expect(_dot(tester), AppTokens.dark.successText);
  });

  testWidgets('off: a danger dot and its word', (tester) async {
    await _pump(tester, on: false, theme: AppTheme.light);

    expect(find.text('موقوف'), findsOneWidget);
    expect(find.text('يعمل'), findsNothing);
    expect(_dot(tester), AppTokens.light.errorText);
  });

  testWidgets('fits a 360px phone at text x2', (tester) async {
    await _pump(tester, on: false, theme: AppTheme.dark, scale: 2);

    expect(find.text('موقوف'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
