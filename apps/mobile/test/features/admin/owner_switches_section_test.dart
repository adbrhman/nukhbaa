/// The owners' switches (script 289) through the real providers and the
/// real `AdminApi`, over the auth harness's fake server: «الإدارة العامة
/// للمالك» (the center has its own test);
/// the crowning switch shows its state and its
/// last change, and turns only once a reason is typed. Also drawn at 360px
/// with text x2.
library;

import 'dart:convert';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/ui/app_button.dart';
import 'package:mobile/features/admin/screens/sections/owner_switches_section.dart';
import 'package:mobile/features/admin/widgets/admin_confirm_sheet.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';
import '../../support/tap_targets.dart';

const AuthenticatedUserDto _owner = AuthenticatedUserDto(
  userId: 'u-owner-id',
  role: 'admin',
  status: 'active',
  email: 'owner@example.com',
  isOwner: true,
);

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: const {'content-type': 'application/json'},
);

// NK289_16
final class _Server {
  _Server({this.reason, this.by, this.key = 'crowning'});

  final String key;

  bool on = true;
  String? reason;
  String? by;
  String at = '2026-11-20T00:00:00.000Z';
  final List<http.Request> requests = <http.Request>[];

  Map<String, Object?> _line() => {
    'key': key,
    'is_on': on,
    'reason': reason,
    'changed_by': by,
    'changed_at': at,
  };

  Future<http.Response> handle(http.Request request) async {
    requests.add(request);
    final String path = request.url.path;
    if (path == '/owner/switches') {
      return _json({
        'schema_version': 1,
        'switches': [_line()],
      });
    }
    if (path == '/owner/switches/$key' && request.method == 'PUT') {
      final Map<String, Object?> body =
          (jsonDecode(request.body) as Map<Object?, Object?>)
              .cast<String, Object?>();
      on = body['is_on']! as bool;
      reason = body['reason']! as String;
      by = 'you';
      at = '2026-11-30T18:00:00.000Z';
      return _json(_line());
    }
    return okMe(_owner);
  }

  List<http.Request> to(String path) => [
    for (final r in requests)
      if (r.url.path == path) r,
  ];
}

Future<void> _open(
  WidgetTester tester,
  _Server server,
  Widget body, {
  double textScale = 1.0,
}) async {
  const Size size = Size(1080, 2340);
  const double ratio = 3.0;
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = ratio;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final harness = buildAuthHarness(server.handle, seedToken: 'admin-jwt');
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      child: MaterialApp(
        locale: const Locale('ar'),
        home: MediaQuery(
          data: MediaQueryData(
            size: size / ratio,
            textScaler: TextScaler.linear(textScale),
          ),
          child: Scaffold(body: body),
        ),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
      ),
    ),
  );
  await tester.pumpAndSettle();
  await expectTapTargets(tester); // NKadm09d
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

void main() {
  // NKadm03a_10
  testWidgets('shows the crowning on, never changed', (tester) async {
    await _open(tester, _Server(), const OwnerSwitchesSection());

    // NKadm03ca_06
    expect(
      find.descendant(
        of: find.byKey(const Key('admin.switches.crowning')),
        matching: find.text('إيقاف'),
      ),
      findsOneWidget,
    );
    expect(find.text('لم يتغير منذ إنشائه'), findsOneWidget);
  });

  testWidgets('turns the crowning off only with a reason', (tester) async {
    final server = _Server();
    await _open(tester, server, const OwnerSwitchesSection());

    await _tap(tester, const Key('admin.switches.crowning'));
    expect(find.text('إيقاف «تتويج الشهر»'), findsOneWidget);
    final AppButton ok = tester.widget(
      find.byKey(const Key('admin.confirm.ok')),
    );
    expect(ok.onPressed, isNull, reason: 'no reason typed yet');

    await tester.enterText(
      find.byKey(const Key('admin.confirm.reason')),
      'مراجعة نقاط الشهر',
    );
    await tester.pumpAndSettle();
    await _tap(tester, const Key('admin.confirm.ok'));

    final sent = server.to('/owner/switches/crowning').single;
    expect(sent.method, 'PUT');
    expect(jsonDecode(sent.body), {
      'is_on': false,
      'reason': 'مراجعة نقاط الشهر',
    });
    expect(find.text('أُوقف «تتويج الشهر»'), findsOneWidget);
    // NKadm03ca_07
    expect(
      find.descendant(
        of: find.byKey(const Key('admin.switches.crowning')),
        matching: find.text('تشغيل'),
      ),
      findsOneWidget,
    );
    final Text changed = tester.widget(
      find.byKey(const Key('admin.switches.crowning.changed')),
    );
    expect(changed.data, contains('بواسطتك'));
    expect(changed.data, contains('السبب: مراجعة نقاط الشهر'));
  });

  // NKsqd08g3
  testWidgets('the group duels switch is named and turns on', (tester) async {
    final server = _Server(key: 'group_duels')..on = false;
    await _open(tester, server, const OwnerSwitchesSection());

    expect(find.text('المواجهات اليومية'), findsOneWidget);
    await _tap(tester, const Key('admin.switches.group_duels'));
    expect(find.text('تشغيل «المواجهات اليومية»'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('admin.confirm.reason')),
      'فتح المواجهات',
    );
    await tester.pumpAndSettle();
    await _tap(tester, const Key('admin.confirm.ok'));

    final sent = server.to('/owner/switches/group_duels').single;
    expect(jsonDecode(sent.body), {'is_on': true, 'reason': 'فتح المواجهات'});
    expect(find.text('شُغّل «المواجهات اليومية»'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // NKfdl15
  testWidgets('the friend duels switch is named and turns on', (tester) async {
    final server = _Server(key: 'friend_duels')..on = false;
    await _open(tester, server, const OwnerSwitchesSection());

    expect(find.text('تحدّي الغرف'), findsOneWidget);
    await _tap(tester, const Key('admin.switches.friend_duels'));
    expect(find.text('تشغيل «تحدّي الغرف»'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('admin.confirm.reason')),
      'فتح الغرف',
    );
    await tester.pumpAndSettle();
    await _tap(tester, const Key('admin.confirm.ok'));

    final sent = server.to('/owner/switches/friend_duels').single;
    expect(jsonDecode(sent.body), {'is_on': true, 'reason': 'فتح الغرف'});
    expect(find.text('شُغّل «تحدّي الغرف»'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a cancelled dialog changes nothing', (tester) async {
    final server = _Server();
    await _open(tester, server, const OwnerSwitchesSection());

    await _tap(tester, const Key('admin.switches.crowning'));
    await _tap(tester, const Key('admin.confirm.cancel'));

    expect(server.to('/owner/switches/crowning'), isEmpty);
    // NKadm03ca_08
    expect(
      find.descendant(
        of: find.byKey(const Key('admin.switches.crowning')),
        matching: find.text('إيقاف'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a change from the SQL editor says so', (tester) async {
    final server = _Server(reason: 'إيقاف احترازي', by: 'sql')..on = false;
    await _open(tester, server, const OwnerSwitchesSection());

    final Text changed = tester.widget(
      find.byKey(const Key('admin.switches.crowning.changed')),
    );
    expect(changed.data, contains('من محرر SQL'));
    expect(
      find.byKey(const Key('admin.switches.crowning.state')),
      findsOneWidget,
    );
  });

  // NKadm03ca_09
  testWidgets('stopping predictions is held, not tapped', (tester) async {
    final server = _Server(key: 'predictions');
    await _open(tester, server, const OwnerSwitchesSection());

    await _tap(tester, const Key('admin.switches.predictions'));
    await tester.enterText(
      find.byKey(const Key('admin.confirm.reason')),
      'خلل في الحفظ',
    );
    await tester.pumpAndSettle();
    await _tap(tester, const Key('admin.confirm.ok'));
    expect(server.to('/owner/switches/predictions'), isEmpty);

    final TestGesture gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('admin.confirm.ok'))),
    );
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    await tester.pump(adminHoldDuration + const Duration(milliseconds: 100));
    await gesture.up();
    await tester.pumpAndSettle();

    final sent = server.to('/owner/switches/predictions').single;
    expect(jsonDecode(sent.body), {'is_on': false, 'reason': 'خلل في الحفظ'});
  });

  testWidgets('fits a 360px phone at text x2', (tester) async {
    final server = _Server(reason: 'مراجعة نقاط الشهر قبل التتويج', by: 'other')
      ..on = false;
    await _open(tester, server, const OwnerSwitchesSection(), textScale: 2.0);

    expect(tester.takeException(), isNull);
    // script 292: the card of the app's mode sits above the switches now.
    await tester.scrollUntilVisible(
      find.text('تتويج الشهر'),
      200,
      scrollable: find.descendant(
        of: find.byKey(const Key('admin.switches.list')),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('تتويج الشهر'), findsOneWidget);
  });
}
