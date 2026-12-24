/// The admin loading and failure states (adm01d): rows in the shape of what is
/// coming, and a failure in words with a retry, on a 360px phone at text x2.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/admin/widgets/admin_ui_kit.dart';
import 'package:shared/shared.dart';

const String _offline =
    'تعذّر الاتصال بالخادم. تحقّق من اتصالك وحاول مرة أخرى.';

const Key _retry = Key('test.retry');

// Never pumpAndSettle here: the shimmer and the button spinner do not end.
Future<void> _pump(
  WidgetTester tester, {
  required Widget child,
  double scale = 1,
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      builder: (context, app) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: Directionality(textDirection: TextDirection.rtl, child: app!),
      ),
      home: Scaffold(body: ListView(children: <Widget>[child])),
    ),
  );
}

void main() {
  testWidgets('loading: one 56px bar per row, announced once', (tester) async {
    await _pump(tester, child: const AdminSkeletonRows(rows: 4));

    final Finder bars = find.byWidgetPredicate(
      (Widget w) => w.runtimeType.toString() == 'AppSkeleton',
    );
    expect(bars, findsNWidgets(4));
    expect(tester.getSize(bars.first), const Size(360, adminSectionRowHeight));
    expect(find.bySemanticsLabel('جارٍ التحميل…'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('failure: says what and why, and retries', (tester) async {
    int retries = 0;
    await _pump(
      tester,
      child: AdminFailureCard(
        title: 'تعذّر تحميل المفاتيح',
        error: const AppError.transient('client.offline', 'offline'),
        onRetry: () => retries++,
        retryKey: _retry,
      ),
    );

    expect(find.text('تعذّر تحميل المفاتيح'), findsOneWidget);
    expect(find.text(_offline), findsOneWidget);
    expect(
      tester.getSemantics(find.text(_offline)),
      isSemantics(isLiveRegion: true),
    );
    expect(tester.getSize(find.byKey(_retry)).height, greaterThanOrEqualTo(48));

    await tester.tap(find.byKey(_retry));
    expect(retries, 1);
  });

  testWidgets('a thrown bug never reaches the screen as text', (tester) async {
    await _pump(
      tester,
      child: AdminFailureCard(
        title: 'تعذّر التحميل',
        error: StateError('secret internals'),
        onRetry: () {},
      ),
    );

    expect(find.text(_offline), findsOneWidget);
    expect(find.textContaining('secret internals'), findsNothing);
  });

  testWidgets('while retrying, the button spins and ignores a tap', (
    tester,
  ) async {
    int retries = 0;
    await _pump(
      tester,
      child: AdminFailureCard(
        title: 'تعذّر التحميل',
        error: StateError('x'),
        onRetry: () => retries++,
        retrying: true,
        retryKey: _retry,
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byKey(_retry));
    expect(retries, 0);
  });

  testWidgets('fits a 360px phone at text x2', (tester) async {
    await _pump(
      tester,
      scale: 2,
      child: AdminFailureCard(
        title: 'تعذّر تحميل إشعارات المشرفين المنتظرة للمراجعة',
        error: StateError('x'),
        onRetry: () {},
        retryKey: _retry,
      ),
    );

    expect(find.text('إعادة المحاولة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
