/// The admin section row (adm01c): the name, the state line, a 56px target,
/// and a 360px phone at text x2 with a status pill.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/core/ui/forward_chevron.dart';
import 'package:mobile/features/admin/widgets/admin_ui_kit.dart';

Future<void> _pump(
  WidgetTester tester, {
  required Widget row,
  double scale = 1,
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
      home: Scaffold(body: Column(children: <Widget>[row])),
    ),
  );
}

void main() {
  testWidgets('shows the name and the state, and opens on any edge', (
    tester,
  ) async {
    int taps = 0;
    await _pump(
      tester,
      row: AdminSectionRow(
        title: 'دوري المواجهات',
        status: '4 مفاتيح تعمل',
        icon: Icons.sports_rounded,
        onTap: () => taps++,
      ),
    );

    expect(find.text('دوري المواجهات'), findsOneWidget);
    expect(find.text('4 مفاتيح تعمل'), findsOneWidget);
    final Rect row = tester.getRect(find.byType(AdminSectionRow));
    expect(row.width, 360);
    expect(row.height, greaterThanOrEqualTo(adminSectionRowHeight));

    await tester.tapAt(row.centerLeft + const Offset(4, 0));
    await tester.tapAt(row.centerRight - const Offset(4, 0));
    await tester.pumpAndSettle();
    expect(taps, 2);
  });

  testWidgets('a name alone still makes a 56px row', (tester) async {
    await _pump(
      tester,
      row: AdminSectionRow(title: 'الغرف', onTap: () {}),
    );

    expect(
      tester.getSize(find.byType(AdminSectionRow)).height,
      greaterThanOrEqualTo(adminSectionRowHeight),
    );
  });

  testWidgets('a screen reader meets one button', (tester) async {
    await _pump(
      tester,
      row: AdminSectionRow(title: 'الغرف', status: 'تعمل', onTap: () {}),
    );

    expect(
      tester.getSemantics(find.text('الغرف')),
      isSemantics(isButton: true, hasTapAction: true),
    );
  });

  testWidgets('fits a 360px phone at text x2 with a pill', (tester) async {
    await _pump(
      tester,
      scale: 2,
      row: AdminSectionRow(
        title: 'مراجعة إشعارات المشرفين قبل الإرسال',
        status: 'الإشعارات تنتظر موافقة المالك',
        icon: Icons.campaign_outlined,
        trailing: const AdminStatusPill(on: false),
        onTap: () {},
      ),
    );

    expect(tester.takeException(), isNull);
    // Arabic reads right to left, so forward is the left edge.
    expect(
      tester.getCenter(find.byType(ForwardChevron)).dx,
      lessThan(tester.getCenter(find.text('موقوف')).dx),
    );
  });
}
