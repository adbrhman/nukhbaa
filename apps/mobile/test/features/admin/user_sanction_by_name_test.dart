/// The admin's users tab through its real providers and `AdminApi`, over
/// the auth harness's fake server: an account is found by its name, shown
/// by its name (never its id), renamed with the reason typed, and suspended.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/admin/screens/admin_players_page.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';

const String _id = '22222222-2222-4222-8222-222222222222';

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: const {'content-type': 'application/json'},
);

Map<String, Object?> _user(String name, String status) => {
  'schema_version': 1,
  'id': _id,
  'email': 'semo@t.io',
  'display_name': name,
  'status': status,
};

final class _Server {
  // NKadm06bb_t1
  _Server({this.sealed = 0, this.refuseName = false});

  final bool refuseName;

  /// The matches not yet started the history only counts (script 261).
  final int sealed;
  final List<http.Request> requests = <http.Request>[];

  Future<http.Response> handle(http.Request request) async {
    requests.add(request);
    final String path = request.url.path;
    if (path == '/admin/users') {
      return _json({
        'schema_version': 1,
        'users': [_user('Semo', 'active')],
      });
    }
    if (path == '/admin/users/$_id/fixture-predictions') {
      return _json({
        'schema_version': 1,
        'user': _user('Semo', 'active'),
        'prediction_count': 0,
        'exact_count': 0,
        'correct_double_count': 0,
        'total_points': 0,
        'predictions': <Object?>[],
        'sealed_count': sealed,
      });
    }
    if (path == '/admin/users/$_id/display-name') {
      // NKadm06bb_t2
      if (refuseName) {
        return _json(const {
          'schema_version': 1,
          'code': 'test.name_taken',
          'message': 'taken',
        }, 409);
      }
      final body = jsonDecode(request.body) as Map<String, Object?>;
      return _json(_user(body['display_name']! as String, 'active'));
    }
    if (path == '/admin/users/$_id/suspend') {
      return _json(const {
        'schema_version': 1,
        'user_id': _id,
        'status': 'suspended',
      });
    }
    if (path == '/admin/audit') {
      return _json(const {'schema_version': 1, 'entries': <Object?>[]});
    }
    return okMe(sampleUser);
  }

  List<http.Request> to(String path) => [
    for (final r in requests)
      if (r.url.path == path) r,
  ];
}

Future<void> _openAndPick(
  WidgetTester tester,
  _Server server, {
  // NKadm06bb_t8
  double height = 12000,
}) async {
  tester.view.physicalSize = Size(1080, height);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final harness = buildAuthHarness(server.handle, seedToken: 'admin-jwt');
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      child: MaterialApp(
        // NKadm06a_t1: the search opens the player's own page.
        home: Scaffold(body: AdminPlayersPage(onOpen: (_) {})),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byKey(const Key('admin.users.predictionSearch.field')),
    'semo',
  );
  await tester.tap(
    find.byKey(const Key('admin.users.predictionSearch.button')),
  );
  await tester.pumpAndSettle();
  await tester.tap(
    find.byKey(const Key('admin.users.predictionSearch.result.$_id')),
  );
  await tester.pumpAndSettle();
}

String? _heading(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('admin.users.selectedName'))).data;

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the matches not yet started are only counted (script 262)', (
    tester,
  ) async {
    // Tall enough that the lazy list builds the history below the cards.
    await _openAndPick(tester, _Server(sealed: 3), height: 12000);

    final Finder sealed = find.byKey(
      const Key('admin.users.predictionSearch.sealed'),
    );
    expect(sealed, findsOneWidget);
    expect(
      tester.widget<Text>(sealed).data,
      startsWith('3 من توقعاته لمباريات لم تبدأ'),
    );
  });

  testWidgets('nothing sealed, no line', (tester) async {
    await _openAndPick(tester, _Server(), height: 12000);

    // The history is built (its empty card), so findsNothing means it.
    expect(find.text('لا توجد توقعات ضمن الفلتر المحدد.'), findsOneWidget);
    expect(
      find.byKey(const Key('admin.users.predictionSearch.sealed')),
      findsNothing,
    );
  });

  testWidgets('the picked account is shown by its name, never its id', (
    tester,
  ) async {
    await _openAndPick(tester, _Server());

    // The name field holds the name too, so the heading is read by its key.
    expect(_heading(tester), 'Semo');
    expect(find.textContaining(_id), findsNothing);
  });

  // NKadm06bb_t3
  testWidgets('renames the account with the reason typed', (tester) async {
    final server = _Server();
    await _openAndPick(tester, server);

    await _tap(tester, const Key('admin.users.renameRow'));
    await tester.enterText(
      find.byKey(const Key('admin.users.nameField')),
      'Semo Ali',
    );
    await tester.enterText(
      find.byKey(const Key('admin.users.reasonField')),
      'اسم أوضح',
    );
    await tester.pumpAndSettle();
    await _tap(tester, const Key('admin.users.rename'));

    final sent = server.to('/admin/users/$_id/display-name').single;
    expect(jsonDecode(sent.body), {
      'schema_version': 1,
      'display_name': 'Semo Ali',
      'reason': 'اسم أوضح',
    });
    expect(find.byKey(const Key('admin.users.nameField')), findsNothing);
    expect(find.text('تم تعديل الاسم إلى «Semo Ali»'), findsOneWidget);
    expect(_heading(tester), 'Semo Ali');
  });

  testWidgets('a refused name stays in the sheet', (tester) async {
    final server = _Server(refuseName: true);
    await _openAndPick(tester, server);

    await _tap(tester, const Key('admin.users.renameRow'));
    await tester.enterText(
      find.byKey(const Key('admin.users.reasonField')),
      'اسم أوضح',
    );
    await tester.pumpAndSettle();
    await _tap(tester, const Key('admin.users.rename'));

    expect(find.byKey(const Key('admin.users.renameMessage')), findsOneWidget);
    expect(find.byKey(const Key('admin.users.nameField')), findsOneWidget);
    expect(_heading(tester), 'Semo');
  });

  testWidgets('no request leaves without a reason', (tester) async {
    final server = _Server();
    await _openAndPick(tester, server);

    await _tap(tester, const Key('admin.users.renameRow'));
    await _tap(tester, const Key('admin.users.rename'));
    expect(server.to('/admin/users/$_id/display-name'), isEmpty);
    await _tap(tester, const Key('admin.users.renameCancel'));

    await _tap(tester, const Key('admin.users.suspend'));
    await _tap(tester, const Key('admin.confirm.ok'));
    expect(server.to('/admin/users/$_id/suspend'), isEmpty);
    expect(find.byKey(const Key('admin.confirm.reason')), findsOneWidget);
  });

  testWidgets('suspends the account by its name', (tester) async {
    final server = _Server();
    await _openAndPick(tester, server);

    // It asks first, by the name, with the reason (audit L-11).
    await _tap(tester, const Key('admin.users.suspend'));
    expect(find.text('تعليق «Semo»؟'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('admin.confirm.reason')),
      'حساب مكرر',
    );
    await tester.pumpAndSettle();
    await _tap(tester, const Key('admin.confirm.cancel'));
    expect(server.to('/admin/users/$_id/suspend'), isEmpty);

    await _tap(tester, const Key('admin.users.suspend'));
    await tester.enterText(
      find.byKey(const Key('admin.confirm.reason')),
      'حساب مكرر',
    );
    await tester.pumpAndSettle();
    await _tap(tester, const Key('admin.confirm.ok'));

    final sent = server.to('/admin/users/$_id/suspend').single;
    expect(jsonDecode(sent.body), containsPair('reason', 'حساب مكرر'));
    expect(find.text('تم تعليق «Semo» وإخفاؤه من اللوحات'), findsOneWidget);
    expect(find.text('مخفي هو ونقاطه من كل اللوحات'), findsOneWidget);
    // A suspended account offers only the way back.
    expect(find.byKey(const Key('admin.users.reinstate')), findsOneWidget);
    expect(find.byKey(const Key('admin.users.suspend')), findsNothing);
  });
}
