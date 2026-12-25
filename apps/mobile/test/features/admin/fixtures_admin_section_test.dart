/// The admin's matches page through its real providers and the real
/// `CompetitionApi`/`AdminApi`, over the auth harness's fake server: it
/// lists the month's fixtures with the hidden and test ones flagged,
/// filters them, hides one from its row at once, and hides a whole
/// selection only after a confirmation (migration 0098).
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/admin/screens/sections/fixtures_admin_section.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';
import '../../support/tap_targets.dart';

const String _real = '11111111-1111-4111-8111-111111111111';
const String _hidden = '22222222-2222-4222-8222-222222222222';
const String _test = '33333333-3333-4333-8333-333333333333';

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: const {'content-type': 'application/json'},
);

final class _Server {
  final List<http.Request> requests = <http.Request>[];
  final Set<String> hidden = <String>{_hidden};

  Map<String, Object?> _fixture(String id, String home, int day) =>
      <String, Object?>{
        'schema_version': 1,
        'season_id': 'm-10',
        'fixture_id': id,
        'home_team': home,
        'away_team': 'Away $home',
        'kickoff_at': '2026-10-${day}T18:00:00Z',
        if (hidden.contains(id)) 'hidden': true,
        if (id == _test) 'is_test': true,
      };

  Future<http.Response> handle(http.Request request) async {
    requests.add(request);
    final String path = request.url.path;
    if (path == '/months') {
      return _json(<Object?>[
        <String, Object?>{
          'id': 'm-10',
          'competition_id': 'c-1',
          'label': '10/2026',
          'start_at': '2026-09-30T21:00:00Z',
          'end_at': '2026-10-31T21:00:00Z',
        },
      ]);
    }
    if (path == '/seasons/m-10/fixtures') {
      return _json(<Object?>[
        _fixture(_real, 'Real', 20),
        _fixture(_hidden, 'Hidden', 19),
        _fixture(_test, 'Test', 18),
      ]);
    }
    // NKadm05ba_14
    if (path == '/admin/fixtures/$_real/predictions') {
      return _json(<Object?>[]);
    }
    if (request.method == 'DELETE') {
      return _json(<String, Object?>{'schema_version': 1, 'removed': true});
    }
    if (path == '/admin/fixture-visibility') {
      final Map<String, Object?> body =
          jsonDecode(request.body) as Map<String, Object?>;
      final bool hide = body['hidden'] == true;
      final List<String> changed = <String>[
        for (final Object? id in body['fixture_ids']! as List<Object?>)
          if (hidden.contains(id) != hide) id! as String,
      ];
      if (hide) {
        hidden.addAll(changed);
      } else {
        hidden.removeAll(changed);
      }
      return _json(<String, Object?>{
        'schema_version': 1,
        'changed': changed,
        'hidden': hide,
      });
    }
    return okMe(sampleUser);
  }

  List<http.Request> to(String path) => <http.Request>[
    for (final http.Request r in requests)
      if (r.url.path == path) r,
  ];
}

Future<void> _open(WidgetTester tester, _Server server) async {
  // Tall enough that every row is built at once.
  tester.view.physicalSize = const Size(1200, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final harness = buildAuthHarness(server.handle, seedToken: 'admin-jwt');
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      child: MaterialApp(
        home: const Scaffold(body: FixturesAdminSection()),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
      ),
    ),
  );
  await tester.pumpAndSettle();
  await expectTapTargets(tester); // NKadm09d
}

Finder _row(String id) => find.byKey(Key('admin.matches.row.$id'));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

void main() {
  // NKadm05ba_15
  testWidgets('a row opens its sheet; a test match has no merge', (
    tester,
  ) async {
    final _Server server = _Server();
    await _open(tester, server);
    expect(find.byKey(const Key('admin.matches.sheet')), findsNothing);

    await _tap(tester, 'admin.matches.open.$_test');
    expect(find.byKey(const Key('admin.matches.edit.$_test')), findsOneWidget);
    expect(find.byKey(const Key('admin.matches.merge.$_test')), findsNothing);
  });

  testWidgets('the sheet opens the match\'s predictions', (tester) async {
    final _Server server = _Server();
    await _open(tester, server);

    await _tap(tester, 'admin.matches.open.$_real');
    await _tap(tester, 'admin.matches.predictions.$_real');

    expect(server.to('/admin/fixtures/$_real/predictions'), hasLength(1));
  });

  testWidgets('deleting asks in a sheet and sends only when confirmed', (
    tester,
  ) async {
    final _Server server = _Server();
    await _open(tester, server);
    const String path = '/seasons/m-10/fixtures/$_real';

    await _tap(tester, 'admin.matches.open.$_real');
    await _tap(tester, 'admin.matches.delete.$_real');
    await _tap(tester, 'admin.confirm.cancel');
    expect(server.to(path), isEmpty);

    await _tap(tester, 'admin.matches.open.$_real');
    await _tap(tester, 'admin.matches.delete.$_real');
    await _tap(tester, 'admin.confirm.ok');
    expect(server.to(path).single.method, 'DELETE');
  });

  testWidgets('the sheet holds up on a phone at text x2', (tester) async {
    final _Server server = _Server();
    await _open(tester, server);
    tester.view.physicalSize = const Size(360, 800);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();

    final Finder row = find.byKey(const Key('admin.matches.open.$_real'));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('admin.matches.sheet')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opens on the month with every fixture, hidden and test ones '
      'flagged, and the filters narrow the list', (tester) async {
    final _Server server = _Server();
    await _open(tester, server);

    expect(
      server.to('/seasons/m-10/fixtures').last.url.queryParameters,
      <String, String>{'include_hidden': 'true'},
    );
    expect(_row(_real), findsOneWidget);
    expect(_row(_hidden), findsOneWidget);
    expect(_row(_test), findsOneWidget);
    expect(find.byKey(const Key('admin.matches.hiddenBadge')), findsOneWidget);
    expect(find.byKey(const Key('admin.matches.testBadge')), findsOneWidget);

    await _tap(tester, 'admin.matches.filter.hidden');
    expect(_row(_hidden), findsOneWidget);
    expect(_row(_real), findsNothing);
    expect(_row(_test), findsNothing);

    await _tap(tester, 'admin.matches.filter.test');
    expect(_row(_test), findsOneWidget);
    expect(_row(_real), findsNothing);

    await _tap(tester, 'admin.matches.filter.visible');
    expect(_row(_real), findsOneWidget);
    expect(_row(_hidden), findsNothing);
    expect(_row(_test), findsNothing);
  });

  testWidgets('hiding from the row asks first, by the match\'s name; the row '
      'comes back flagged; showing back is immediate (audit L-11)', (
    tester,
  ) async {
    final _Server server = _Server();
    await _open(tester, server);

    await _tap(tester, 'admin.matches.open.$_real'); // NKadm05ba_real
    await _tap(tester, 'admin.matches.toggle.$_real');
    expect(find.byKey(const Key('admin.matches.bulkConfirm')), findsOneWidget);
    expect(find.textContaining('Real'), findsWidgets);
    expect(server.to('/admin/fixture-visibility'), isEmpty);
    await _tap(tester, 'admin.matches.bulkConfirm.ok');

    final List<http.Request> sent = server.to('/admin/fixture-visibility');
    expect(sent, hasLength(1));
    expect(jsonDecode(sent.single.body), <String, Object?>{
      'schema_version': 1,
      'fixture_ids': <Object?>[_real],
      'hidden': true,
    });
    expect(find.byKey(const Key('admin.matches.result')), findsOneWidget);
    expect(
      find.byKey(const Key('admin.matches.hiddenBadge')),
      findsNWidgets(2),
    );

    await _tap(tester, 'admin.matches.open.$_hidden'); // NKadm05ba_hidden
    await _tap(tester, 'admin.matches.toggle.$_hidden');
    expect(
      jsonDecode(server.to('/admin/fixture-visibility').last.body),
      containsPair('hidden', false),
    );
  });

  testWidgets('a whole selection is hidden only after the confirmation', (
    tester,
  ) async {
    final _Server server = _Server();
    await _open(tester, server);

    await _tap(tester, 'admin.matches.selectAll');
    await _tap(tester, 'admin.matches.bulkHide');
    expect(find.byKey(const Key('admin.matches.bulkConfirm')), findsOneWidget);

    await _tap(tester, 'admin.matches.bulkConfirm.cancel');
    expect(server.to('/admin/fixture-visibility'), isEmpty);

    await _tap(tester, 'admin.matches.bulkHide');
    await _tap(tester, 'admin.matches.bulkConfirm.ok');

    final List<http.Request> sent = server.to('/admin/fixture-visibility');
    expect(sent, hasLength(1));
    final Map<String, Object?> body =
        jsonDecode(sent.single.body) as Map<String, Object?>;
    expect((body['fixture_ids']! as List<Object?>).toSet(), <Object?>{
      _real,
      _hidden,
      _test,
    });
    expect(body['hidden'], true);
    expect(server.hidden, <String>{_real, _hidden, _test});
    expect(
      find.byKey(const Key('admin.matches.hiddenBadge')),
      findsNWidgets(3),
    );
  });

  // NKadm05aa_10
  testWidgets('the month reads by name and year, and the add button floats', (
    tester,
  ) async {
    await _open(tester, _Server());

    expect(find.text('أكتوبر 2026'), findsOneWidget);
    expect(
      find.widgetWithText(FloatingActionButton, 'إضافة مباراة'),
      findsOneWidget,
    );
  });

  testWidgets('the search narrows the list and the counts, then clears', (
    tester,
  ) async {
    await _open(tester, _Server());

    await tester.enterText(
      find.byKey(const Key('admin.matches.search')),
      'hidden',
    );
    await tester.pumpAndSettle();
    expect(_row(_hidden), findsOneWidget);
    expect(_row(_real), findsNothing);
    expect(_row(_test), findsNothing);
    expect(find.text('الكل (1)'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('admin.matches.search')),
      'nothing like it',
    );
    await tester.pumpAndSettle();
    expect(find.text('لا مباراة تطابق البحث'), findsOneWidget);

    await _tap(tester, 'admin.matches.search.clear');
    expect(_row(_real), findsOneWidget);
    expect(find.text('الكل (3)'), findsOneWidget);
  });

  test('the search folds alef, taa marbuta and harakat', () {
    expect(adminSearchFold('الأَهْلي'), adminSearchFold('الاهلي'));
    expect(adminSearchFold('القادسية'), adminSearchFold('القادسيه'));
  });

  testWidgets('on a phone at double text size the list fits', (tester) async {
    await _open(tester, _Server());
    tester.view.physicalSize = const Size(360, 4000);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();

    expect(_row(_real), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('selecting one row offers to act on that row alone', (
    tester,
  ) async {
    final _Server server = _Server();
    await _open(tester, server);

    await _tap(tester, 'admin.matches.select.$_hidden');
    await _tap(tester, 'admin.matches.bulkShow');
    await _tap(tester, 'admin.matches.bulkConfirm.ok');

    final Map<String, Object?> body =
        jsonDecode(server.to('/admin/fixture-visibility').single.body)
            as Map<String, Object?>;
    expect(body['fixture_ids'], <Object?>[_hidden]);
    expect(body['hidden'], false);
    expect(find.byKey(const Key('admin.matches.hiddenBadge')), findsNothing);
  });
}
