/// The owner's list of teams with no crest (script 401b2a, over the crests
/// tab of script 266), through the real screen, the real providers and the
/// real `TeamsApi` over the auth harness's fake server: a team that draws a
/// club crest, an uploaded crest or a flag is not listed; the rest are, found
/// by search a page at a time; and the list says why it shows nothing when
/// the club crests are off or the phone holds none yet. Also drawn at 360px
/// with text x2.
///
/// Script 401b2b adds the upload: the owner picks a picture, sees it, and
/// sends it; the team then leaves the list and the log says a crest was
/// uploaded. The picture is converted by the real `teamCrestPng`, so those
/// tests wait on the engine's codecs outside the fake clock (`runAsync`, the
/// pattern of `team_crest_png_test.dart`).
library;

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/crests/club_crests.dart';
import 'package:mobile/core/crests/crest_shelf.dart';
import 'package:mobile/features/admin/screens/sections/club_crests_section.dart';
import 'package:mobile/features/admin/screens/sections/team_crests_panel.dart';
import 'package:mobile/features/admin/widgets/admin_ui_kit.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:shared/shared.dart';

import '../../support/auth_harness.dart';
import '../../support/team_marks.dart';
import '../../support/tap_targets.dart';

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: const {'content-type': 'application/json'},
);

Map<String, Object?> _team(String id, String name) => <String, Object?>{
  'schema_version': 1,
  'id': id,
  'name': name,
  'short_name': null,
  'crest_url': null,
  'league_id': null,
};

/// Five teams: a club whose crest is in the owner's list (by name), a country
/// (its flag ships with the app), a team the owner uploaded a crest for, and
/// two with nothing.
final List<Map<String, Object?>> _catalog = <Map<String, Object?>>[
  _team('t-arsenal', 'Arsenal'),
  _team('t-france', 'France'),
  _team('t-up', 'Uploaded FC'),
  _team('t-zed', 'Zed United'),
  _team('t-quux', 'Quux Town'),
];

final class _Server {
  _Server({this.clubsEnabled = true, List<Map<String, Object?>>? teams})
    : teams = teams ?? _catalog;

  final bool clubsEnabled;
  final List<Map<String, Object?>> teams;
  bool teamsFail = false;

  /// The status the upload route answers (200 takes the picture).
  int uploadStatus = 200;

  /// The teams the owner uploaded a crest for, and what was sent.
  final Set<String> uploaded = <String>{};
  final List<({String id, Uint8List bytes, String? contentType})> uploads =
      <({String id, Uint8List bytes, String? contentType})>[];
  final List<http.Request> requests = <http.Request>[];

  int get catalogReads =>
      requests.where((http.Request r) => r.url.path == '/teams').length;

  int get eventReads => requests
      .where(
        (http.Request r) => r.url.path == '/owner/crests' && r.method == 'GET',
      )
      .length;

  Future<http.Response> handle(http.Request request) async {
    requests.add(request);
    const String teamsPrefix = '/owner/crests/teams/';
    if (request.method == 'POST' && request.url.path.startsWith(teamsPrefix)) {
      if (uploadStatus != 200) {
        return errorEnvelope(uploadStatus, 'validation.invalid', 'bad crest');
      }
      final String id = Uri.decodeComponent(
        request.url.path.substring(teamsPrefix.length),
      );
      uploads.add((
        id: id,
        bytes: request.bodyBytes,
        contentType: request.headers['content-type'],
      ));
      uploaded.add(id);
      return _json(<String, Object?>{'path': 'teams/$id.0a1b2c3d.png'});
    }
    switch (request.url.path) {
      case '/owner/crests':
        return _json(<String, Object?>{
          'schema_version': 1,
          'clubs_enabled': clubsEnabled,
          'crests': <Map<String, Object?>>[
            <String, Object?>{'slug': 'arsenal', 'status': 'active'},
          ],
          'events': <Map<String, Object?>>[
            if (uploaded.isNotEmpty)
              <String, Object?>{
                'action': 'uploaded',
                'reason': 'رفع المالك',
                'at': '2026-12-03T10:00:00Z',
              },
          ],
        });
      case '/teams':
        if (teamsFail) return errorEnvelope(500, 'internal.error', 'boom');
        return _json(teams);
    }
    return okMe(sampleUser);
  }
}

/// What a phone holds once the list was read: the club crest of Arsenal and
/// the crest uploaded for `t-up`.
Future<ClubCrests> _held() async {
  final ClubCrests crests = await crestsHoldingTeams(
    const <String>['t-up'],
    slugs: const <String>['arsenal'],
  );
  addTearDown(crests.dispose);
  return crests;
}

/// What a phone holds when it reads the list from [server]: Arsenal's club
/// crest and a crest for every team uploaded so far, so that reading again
/// after an upload brings the new crest in.
Future<ClubCrests> _heldBy(_Server server) async {
  final ClubCrests crests = ClubCrests(
    shelf: MemoryCrestShelf(),
    readList: () async => Result.ok(
      CrestManifestDto(
        version: 'v${server.uploaded.length}',
        clubsEnabled: true,
        crests: <String, String>{'arsenal': crestUrlOf('arsenal')},
        teams: <String, String>{
          for (final String id in server.uploaded) id: teamCrestUrlOf(id),
        },
      ),
    ),
    readFile: (String url) async => Result.ok(tinyPng),
  );
  await crests.refresh();
  addTearDown(crests.dispose);
  return crests;
}

/// A 64 px green square as a PNG, drawn by `dart:ui` (call it in `runAsync`).
Future<Uint8List> _makePicture() async {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    const ui.Rect.fromLTWH(0, 0, 64, 64),
    ui.Paint()..color = const ui.Color(0xFF2E7D32),
  );
  final ui.Picture picture = recorder.endRecording();
  final ui.Image image = await picture.toImage(64, 64);
  final ByteData? data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

/// Waits, on the real clock, until [finder] matches: the converter's codecs
/// finish outside the fake one. Then lets the dialog or the snack bar that
/// matched finish opening.
Future<void> _until(WidgetTester tester, Finder finder) async {
  for (int i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  // Let the dialog or the snack bar finish opening before it is tapped.
  await tester.pump(const Duration(milliseconds: 300));
}

Finder _pickButton(String id) => find.byKey(Key('admin.teamCrests.pick.$id'));

Future<void> _tapPick(WidgetTester tester, String id) async {
  await tester.ensureVisible(_pickButton(id));
  await tester.pumpAndSettle();
  await tester.tap(_pickButton(id));
  await tester.pump();
}

bool _canPick(WidgetTester tester, String id) =>
    tester.widget<AdminSecondaryButton>(_pickButton(id)).onPressed != null;

Future<void> _open(
  WidgetTester tester,
  _Server server,
  ClubCrests? crests, {
  double height = 6000,
  double textScale = 1.0,
  Future<Uint8List?> Function()? picker,
}) async {
  final Size size = Size(1080, height);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final harness = buildAuthHarness(server.handle, seedToken: 'admin-jwt');
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...harness.overrides,
        if (picker != null) teamCrestPickerProvider.overrideWithValue(picker),
      ],
      retry: (retryCount, error) => null,
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (BuildContext context, Widget? child) => crests == null
            ? child!
            : ClubCrestScope(crests: crests, child: child!),
        home: MediaQuery(
          data: MediaQueryData(
            size: size / 3.0,
            textScaler: TextScaler.linear(textScale),
          ),
          child: const Scaffold(body: ClubCrestsSection()),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await expectTapTargets(tester); // NKadm09d
}

Finder _row(String id) => find.byKey(Key('admin.teamCrests.row.$id'));

void main() {
  testWidgets('lists the teams that draw no crest, no upload and no flag', (
    tester,
  ) async {
    final ClubCrests crests = await _held();
    await _open(tester, _Server(), crests);

    expect(find.text('بلا شعار: 2 من 5'), findsOneWidget);
    expect(_row('t-zed'), findsOneWidget);
    expect(_row('t-quux'), findsOneWidget);
    // A club crest by name, a flag and an uploaded crest each draw a mark.
    expect(_row('t-arsenal'), findsNothing);
    expect(_row('t-france'), findsNothing);
    expect(_row('t-up'), findsNothing);
    // The crests tab itself is still there under it.
    expect(find.byKey(const Key('admin.crests.row.arsenal')), findsOneWidget);
  });

  testWidgets('a team the phone holds no upload for is listed', (tester) async {
    final ClubCrests crests = await crestsHoldingTeams(
      const <String>[],
      slugs: const <String>['arsenal'],
    );
    addTearDown(crests.dispose);
    await _open(tester, _Server(), crests);

    expect(find.text('بلا شعار: 3 من 5'), findsOneWidget);
    expect(_row('t-up'), findsOneWidget);
  });

  testWidgets('the search narrows the list by name', (tester) async {
    final ClubCrests crests = await _held();
    await _open(tester, _Server(), crests);

    await tester.enterText(
      find.byKey(const Key('admin.teamCrests.search')),
      'zed',
    );
    await tester.pumpAndSettle();

    expect(_row('t-zed'), findsOneWidget);
    expect(_row('t-quux'), findsNothing);
    expect(find.text('بلا شعار: 2 من 5'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('admin.teamCrests.search')),
      'nobody',
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('admin.teamCrests.empty')), findsOneWidget);
    expect(_row('t-zed'), findsNothing);
  });

  testWidgets(
    'draws one page of a long list, and the search reaches the rest',
    (tester) async {
      String two(int i) => i.toString().padLeft(2, '0');
      final List<Map<String, Object?>> many = <Map<String, Object?>>[
        for (int i = 0; i < 40; i++) _team('n${two(i)}', 'Nobody ${two(i)}'),
      ];
      final ClubCrests crests = await _held();
      await _open(tester, _Server(teams: many), crests);

      expect(find.text('بلا شعار: 40 من 40'), findsOneWidget);
      expect(_row('n00'), findsOneWidget);
      expect(_row('n${two(teamCrestsPageSize - 1)}'), findsOneWidget);
      expect(_row('n${two(teamCrestsPageSize)}'), findsNothing);
      expect(
        find.text('يظهر $teamCrestsPageSize من 40: اكتب للبحث'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const Key('admin.teamCrests.search')),
        'nobody 35',
      );
      await tester.pumpAndSettle();

      expect(_row('n35'), findsOneWidget);
      expect(find.byKey(const Key('admin.teamCrests.more')), findsNothing);
    },
  );

  testWidgets('says every team has a crest when none is bare', (tester) async {
    final ClubCrests crests = await _held();
    await _open(
      tester,
      _Server(teams: <Map<String, Object?>>[_team('t-france', 'France')]),
      crests,
    );

    expect(find.byKey(const Key('admin.teamCrests.none')), findsOneWidget);
    expect(find.byKey(const Key('admin.teamCrests.search')), findsNothing);
  });

  testWidgets('with the club crests off it says so and asks for no teams', (
    tester,
  ) async {
    final ClubCrests crests = await _held();
    final _Server server = _Server(clubsEnabled: false);
    await _open(tester, server, crests);

    expect(find.byKey(const Key('admin.teamCrests.off')), findsOneWidget);
    expect(_row('t-zed'), findsNothing);
    expect(server.catalogReads, 0);
  });

  testWidgets('a phone holding no crest yet lists nothing and asks for none', (
    tester,
  ) async {
    final ClubCrests crests = await crestsHoldingTeams(const <String>[]);
    addTearDown(crests.dispose);
    final _Server server = _Server();
    await _open(tester, server, crests);

    expect(find.byKey(const Key('admin.teamCrests.notReady')), findsOneWidget);
    expect(_row('t-zed'), findsNothing);
    expect(server.catalogReads, 0);
  });

  testWidgets('without a crest scope it lists nothing either', (tester) async {
    final _Server server = _Server();
    await _open(tester, server, null);

    expect(find.byKey(const Key('admin.teamCrests.notReady')), findsOneWidget);
    expect(server.catalogReads, 0);
  });

  testWidgets('a failed catalog read says so, and retrying lists the teams', (
    tester,
  ) async {
    final ClubCrests crests = await _held();
    final _Server server = _Server()..teamsFail = true;
    await _open(tester, server, crests);

    expect(find.byKey(const Key('admin.teamCrests.loadError')), findsOneWidget);
    expect(_row('t-zed'), findsNothing);

    server.teamsFail = false;
    await tester.tap(find.byKey(const Key('admin.teamCrests.retry')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('admin.teamCrests.loadError')), findsNothing);
    expect(_row('t-zed'), findsOneWidget);
  });

  testWidgets('picks a picture, previews it, uploads it, and the team leaves '
      'the list', (tester) async {
    final Uint8List picture = (await tester.runAsync(_makePicture))!;
    final _Server server = _Server();
    final ClubCrests crests = await _heldBy(server);
    await _open(tester, server, crests, picker: () async => picture);

    expect(find.text('بلا شعار: 3 من 5'), findsOneWidget);
    expect(find.textContaining('رُفع شعار فريق'), findsNothing);
    final int reads = server.eventReads;

    await _tapPick(tester, 't-zed');
    await _until(tester, find.byKey(const Key('admin.teamCrests.preview')));

    expect(find.byKey(const Key('admin.teamCrests.preview')), findsOneWidget);
    expect(find.text('رفع هذا الشعار لـ«Zed United»؟'), findsOneWidget);
    // Nothing is sent before «رفع».
    expect(server.uploads, isEmpty);

    await tester.tap(find.byKey(const Key('admin.teamCrests.upload')));
    await tester.pumpAndSettle();

    expect(server.uploads, hasLength(1));
    final upload = server.uploads.single;
    expect(upload.id, 't-zed');
    expect(upload.contentType, startsWith('image/png'));
    expect(upload.bytes.sublist(0, 8), <int>[137, 80, 78, 71, 13, 10, 26, 10]);
    expect(upload.bytes.length, lessThanOrEqualTo(ClubCrests.maxBytes));
    expect(find.text('رُفع شعار «Zed United»'), findsOneWidget);
    // The phone read its crests again, so the team is out of the list ...
    expect(find.text('بلا شعار: 2 من 5'), findsOneWidget);
    expect(_row('t-zed'), findsNothing);
    expect(_row('t-quux'), findsOneWidget);
    // ... and the owner's log was read again and says so.
    expect(server.eventReads, greaterThan(reads));
    expect(find.textContaining('رُفع شعار فريق'), findsOneWidget);
  });

  testWidgets('cancelling the preview sends nothing', (tester) async {
    final Uint8List picture = (await tester.runAsync(_makePicture))!;
    final _Server server = _Server();
    final ClubCrests crests = await _heldBy(server);
    await _open(tester, server, crests, picker: () async => picture);

    await _tapPick(tester, 't-zed');
    await _until(tester, find.byKey(const Key('admin.teamCrests.preview')));
    await tester.tap(find.byKey(const Key('admin.teamCrests.cancel')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('admin.teamCrests.preview')), findsNothing);
    expect(server.uploads, isEmpty);
    expect(_row('t-zed'), findsOneWidget);
    expect(_canPick(tester, 't-zed'), isTrue);
  });

  testWidgets('a closed gallery sends nothing', (tester) async {
    final _Server server = _Server();
    final ClubCrests crests = await _heldBy(server);
    await _open(tester, server, crests, picker: () async => null);

    await _tapPick(tester, 't-zed');
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('admin.teamCrests.preview')), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    expect(server.uploads, isEmpty);
    expect(_canPick(tester, 't-zed'), isTrue);
  });

  testWidgets('a file that is not a picture is refused before any preview', (
    tester,
  ) async {
    final _Server server = _Server();
    final ClubCrests crests = await _heldBy(server);
    final Uint8List text = Uint8List.fromList(utf8.encode('not a picture'));
    await _open(tester, server, crests, picker: () async => text);

    await _tapPick(tester, 't-zed');
    await _until(tester, find.byKey(const Key('admin.teamCrests.refused')));

    expect(find.byKey(const Key('admin.teamCrests.refused')), findsOneWidget);
    expect(find.byKey(const Key('admin.teamCrests.preview')), findsNothing);
    expect(server.uploads, isEmpty);
    expect(_canPick(tester, 't-zed'), isTrue);
  });

  testWidgets('a gallery that cannot open says so', (tester) async {
    final _Server server = _Server();
    final ClubCrests crests = await _heldBy(server);
    await _open(
      tester,
      server,
      crests,
      picker: () async => throw StateError('no gallery'),
    );

    await _tapPick(tester, 't-zed');
    await tester.pumpAndSettle();

    expect(find.text('تعذّر فتح الصور. حاول مرة أخرى.'), findsOneWidget);
    expect(server.uploads, isEmpty);
    expect(_canPick(tester, 't-zed'), isTrue);
  });

  testWidgets('a refused upload says so and keeps the team in the list', (
    tester,
  ) async {
    final Uint8List picture = (await tester.runAsync(_makePicture))!;
    final _Server server = _Server()..uploadStatus = 400;
    final ClubCrests crests = await _heldBy(server);
    await _open(tester, server, crests, picker: () async => picture);

    await _tapPick(tester, 't-zed');
    await _until(tester, find.byKey(const Key('admin.teamCrests.preview')));
    await tester.tap(find.byKey(const Key('admin.teamCrests.upload')));
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('رُفع شعار «Zed United»'), findsNothing);
    expect(find.text('بلا شعار: 3 من 5'), findsOneWidget);
    expect(_row('t-zed'), findsOneWidget);
    expect(find.textContaining('رُفع شعار فريق'), findsNothing);
    expect(_canPick(tester, 't-zed'), isTrue);
  });

  testWidgets('each team\'s button reads the team (script 272)', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    try {
      final ClubCrests crests = await _held();
      await _open(tester, _Server(), crests);

      expect(
        tester.getSemantics(_pickButton('t-zed')).label,
        'اختر صورة: Zed United',
      );
    } finally {
      handle.dispose();
    }
  });

  testWidgets('fits a 360px phone at text x2', (tester) async {
    final ClubCrests crests = await _held();
    await _open(tester, _Server(), crests, textScale: 2.0);

    expect(_row('t-zed'), findsOneWidget);
    expect(_row('t-quux'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
