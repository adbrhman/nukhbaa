/// مركز المالك (adm03a) through the real providers and the real `AdminApi`,
/// over the auth harness's fake server: the four groups and their rows, the
/// state lines, a tool's own page and the way back, the search by name and by
/// synonym, a failed read, and 360px with text x2.
library;

import 'dart:convert';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/admin/admin_shell.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';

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

Map<String, Object?> _switch(String key, {required bool on}) => {
  'key': key,
  'is_on': on,
  'reason': null,
  'changed_by': null,
  'changed_at': '2026-12-20T00:00:00.000Z',
};

final class _Server {
  _Server({this.mode = 'normal', this.failSwitches = false});

  final String mode;
  final bool failSwitches;
  final List<http.Request> requests = <http.Request>[];

  Future<http.Response> handle(http.Request request) async {
    requests.add(request);
    final String path = request.url.path;
    if (path == '/owner/switches') {
      if (failSwitches) return _json(<String, Object?>{}, 500);
      return _json({
        'schema_version': 1,
        'switches': [
          _switch('crowning', on: false),
          _switch('predictions', on: true),
          _switch('chat', on: true),
          _switch('h2h_cup', on: true),
          _switch('friend_duels', on: true),
        ],
      });
    }
    if (path == '/owner/mode') {
      return _json({
        'schema_version': 1,
        'mode': mode,
        'reason': null,
        'changed_by': null,
        'changed_at': '2026-12-20T00:00:00.000Z',
      });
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
  _Server server, {
  Size size = const Size(400, 1600),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final harness = buildAuthHarness(server.handle, seedToken: 'admin-jwt');
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      retry: (retryCount, error) => null,
      child: const MaterialApp(
        locale: Locale('ar'),
        home: Scaffold(body: OwnerGeneralSection()),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Finder _row(String id) => find.byKey(Key('admin.owner.row.$id'));

/// [text] inside the row [id].
Finder _inRow(String id, String text) =>
    find.descendant(of: _row(id), matching: find.text(text));

void main() {
  testWidgets('the run group is open and says how things stand', (
    tester,
  ) async {
    await _open(tester, _Server());

    for (final String id in <String>[
      'mode',
      'play',
      'h2hSwitches',
      'roomsSwitch',
      'release',
    ]) {
      expect(_row(id), findsOneWidget);
    }
    expect(_inRow('mode', 'عادي'), findsOneWidget);
    expect(_inRow('play', 'موقوف: تتويج الشهر'), findsOneWidget);
    expect(_inRow('h2hSwitches', 'كلها تعمل'), findsOneWidget);
    expect(_inRow('roomsSwitch', 'يعمل'), findsOneWidget);
    expect(_row('admins'), findsNothing);
    expect(_row('hidden'), findsNothing);
  });

  testWidgets('a group opens and closes on its title', (tester) async {
    await _open(tester, _Server());

    await _tap(tester, 'admin.owner.group.staff');
    for (final String id in <String>[
      'admins',
      'activity',
      'myAudit',
      'password',
    ]) {
      expect(_row(id), findsOneWidget);
    }

    await _tap(tester, 'admin.owner.group.staff');
    expect(_row('admins'), findsNothing);
  });

  testWidgets('a row opens its own part, and back returns', (tester) async {
    await _open(tester, _Server());
    await _tap(tester, 'admin.owner.row.h2hSwitches');

    expect(
      find.byKey(const Key('admin.owner.page.h2hSwitches')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('admin.switches.chat')), findsOneWidget);
    expect(find.byKey(const Key('admin.switches.crowning')), findsNothing);
    expect(find.byKey(const Key('admin.mode.card')), findsNothing);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('admin.owner.page.h2hSwitches')), findsNothing);
    expect(_row('h2hSwitches'), findsOneWidget);
  });

  testWidgets('the mode page does not wait for the switches', (tester) async {
    await _open(tester, _Server(failSwitches: true, mode: 'closed'));

    expect(_inRow('play', 'تعذّر التحميل'), findsOneWidget);
    expect(_inRow('play', 'كلها تعمل'), findsNothing);
    expect(_inRow('mode', 'مغلق'), findsOneWidget);
    expect(_inRow('mode', 'صيانة'), findsOneWidget);

    await _tap(tester, 'admin.owner.row.mode');

    expect(find.byKey(const Key('admin.mode.card')), findsOneWidget);
    expect(find.byKey(const Key('admin.switches.loadError')), findsNothing);
  });

  testWidgets('a search finds by name and by synonym, in any group', (
    tester,
  ) async {
    await _open(tester, _Server());

    // «المخفيون» is the old tab's name, and its group is closed.
    await tester.enterText(
      find.byKey(const Key('admin.owner.search')),
      'المخفيون',
    );
    await tester.pumpAndSettle();
    expect(_row('hidden'), findsOneWidget);
    expect(_row('mode'), findsNothing);

    // Without the hamza.
    await tester.enterText(
      find.byKey(const Key('admin.owner.search')),
      'اعلانات',
    );
    await tester.pumpAndSettle();
    expect(_row('announcements'), findsOneWidget);
    expect(_row('hidden'), findsNothing);

    await tester.enterText(find.byKey(const Key('admin.owner.search')), 'زززز');
    await tester.pumpAndSettle();
    expect(find.text('لا أداة بهذا الاسم'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('admin.owner.search')), '');
    await tester.pumpAndSettle();
    expect(_row('mode'), findsOneWidget);
    expect(_row('hidden'), findsNothing);
  });

  testWidgets('the release page reads no switches of its own', (tester) async {
    final _Server server = _Server();
    await _open(tester, server);
    final int reads = server.to('/owner/switches').length;

    await _tap(tester, 'admin.owner.row.release');

    expect(find.byKey(const Key('admin.owner.page.release')), findsOneWidget);
    expect(find.byKey(const Key('admin.switches.list')), findsNothing);
    expect(server.to('/owner/switches'), hasLength(reads));
  });

  testWidgets('fits a 360px phone at text x2, every group open', (
    tester,
  ) async {
    await _open(
      tester,
      _Server(mode: 'read_only'),
      size: const Size(360, 4000),
      textScale: 2,
    );

    await _tap(tester, 'admin.owner.group.content');
    await _tap(tester, 'admin.owner.group.staff');
    await _tap(tester, 'admin.owner.group.players');

    expect(_row('hidden'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
