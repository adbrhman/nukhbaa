/// The admin's crowning through the real section, its real providers and the
/// real `AdminApi` / `LeaderboardsApi`, over the auth harness's fake server:
/// the month's final board is drawn as the server ranked it, only a player
/// ranked first can be chosen, the picture the admin gives shows
/// in the preview -- and in the real leaderboard screen, the rehearsal --
/// before anything is sent, and the crowning then the picture reach the
/// server with their values.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/admin/screens/sections/champion_admin_section.dart';
import 'package:mobile/features/leaderboards/leaderboards_screen.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';
import '../../support/tap_targets.dart';

/// A 1x1 transparent PNG.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: const {'content-type': 'application/json'},
);

final class _Server {
  _Server({this.ended = true, this.unscored = 0});

  final bool ended;
  final int unscored;
  final List<http.Request> requests = <http.Request>[];
  bool crowned = false;
  bool hasPhoto = false;
  bool podiumSet = false;

  Map<String, Object?> _second() => <String, Object?>{
    'season_id': 'm-9',
    'place': 2,
    'user_id': 'u-2',
    'display_name': 'Sara',
    'points': 40,
    'exact_count': 5,
    'decided_count': 30,
  };

  Map<String, Object?> _champion() => <String, Object?>{
    'season_id': 'm-9',
    'season_label': '09/2026',
    'user_id': 'u-1',
    'display_name': 'Ahmad',
    'points': 42,
    'exact_count': 6,
    'decided_count': 30,
    'referral_points': 2,
    'crowned_at': '2026-10-01T12:00:00.000Z',
    'celebrate_until': '2026-10-03T12:00:00.000Z',
    if (hasPhoto) 'photo_url': '/champions/m-9/photos/u-1?v=1',
  };

  Future<http.Response> handle(http.Request request) async {
    requests.add(request);
    final String path = request.url.path;
    if (path == '/months') {
      return _json(<Object?>[
        <String, Object?>{
          'id': 'm-9',
          'competition_id': 'c-1',
          'label': '09/2026',
          'start_at': '2026-08-31T21:00:00Z',
          'end_at': '2026-09-30T21:00:00Z',
        },
      ]);
    }
    if (path == '/admin/champions/m-9' && request.method == 'GET') {
      return _json(<String, Object?>{
        'schema_version': 1,
        'season_id': 'm-9',
        'season_label': '09/2026',
        'ended': ended,
        'unscored_fixtures': unscored,
        'crowned': crowned ? <String>['u-1'] : <String>[],
        'candidates': <Map<String, Object?>>[
          <String, Object?>{
            'rank': 1,
            'user_id': 'u-1',
            'display_name': 'Ahmad',
            'points': 42,
            'exact_count': 6,
            'decided_count': 30,
            'referral_points': 2,
          },
          <String, Object?>{
            'rank': 2,
            'user_id': 'u-2',
            'display_name': 'Sara',
            'points': 40,
            'exact_count': 5,
            'decided_count': 30,
            'referral_points': 0,
          },
        ],
      });
    }
    if (path == '/admin/champions/m-9' && request.method == 'POST') {
      crowned = true;
      return _json(<String, Object?>{
        'schema_version': 1,
        'champions': <Object?>[_champion()],
      });
    }
    if (path == '/admin/champions/m-9/photos/u-1') {
      hasPhoto = true;
      return _json(<String, Object?>{
        'schema_version': 1,
        'champions': <Object?>[_champion()],
      });
    }
    if (path == '/admin/champions/m-9/podium' && request.method == 'POST') {
      podiumSet = true;
      return _json(<String, Object?>{
        'podium': <Object?>[_second()],
      });
    }
    if (path == '/admin/champions/m-9/photos/u-2') {
      return _json(<String, Object?>{
        'schema_version': 1,
        'champions': <Object?>[_champion()],
      });
    }
    if (path == '/me/active-seasons') {
      return _json(<Object?>[]);
    }
    if (path == '/champions') {
      return _json(<String, Object?>{
        'schema_version': 1,
        'champions': crowned ? <Object?>[_champion()] : <Object?>[],
        'podium': podiumSet ? <Object?>[_second()] : <Object?>[],
      });
    }
    return http.Response('not found', 404);
  }
}

Future<void> _open(
  WidgetTester tester,
  _Server server, {
  ChampionPhotoPicker? pick,
  bool realTheme = false,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
  final harness = buildAuthHarness(server.handle, seedToken: 'admin-jwt');
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      retry: (retryCount, error) => null,
      child: MaterialApp(
        theme: realTheme ? AppTheme.dark : null,
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: ChampionAdminSection(
            pickPhoto: pick ?? () async => (bytes: _png, mime: 'image/png'),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('admin.fixtures.monthField.field')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('admin.fixtures.monthField.m-9')).last);
  await tester.pumpAndSettle();
  await expectTapTargets(tester); // NKadm09d
}

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

Checkbox _box(WidgetTester tester, String userId) =>
    tester.widget<Checkbox>(find.byKey(Key('admin.champions.choose.$userId')));

/// Whether the crowning button can be pressed.
bool _crownEnabled(WidgetTester tester) =>
    tester
        .widget<FilledButton>(
          find.descendant(
            of: find.byKey(const Key('admin.champions.crown')),
            matching: find.byType(FilledButton),
          ),
        )
        .onPressed !=
    null;

void main() {
  testWidgets('choose, add the picture, preview, crown', (tester) async {
    final server = _Server();
    await _open(tester, server);

    // The final board as the server ranked it; only the first can be chosen.
    expect(
      find.byKey(const Key('admin.champions.candidate.u-1')),
      findsOneWidget,
    );
    expect(_box(tester, 'u-1').onChanged, isNotNull);
    expect(_box(tester, 'u-2').onChanged, isNull);
    expect(
      find.descendant(
        of: find.byKey(const Key('admin.champions.candidate.u-1')),
        matching: find.textContaining('\u200E20%'),
      ),
      findsOneWidget,
    );
    expect(_crownEnabled(tester), isFalse);

    await tester.tap(find.byKey(const Key('admin.champions.choose.u-1')));
    await tester.pumpAndSettle();
    expect(_crownEnabled(tester), isTrue);

    // The picture stays on the device until the crowning; the preview shows
    // it already, exactly as the leaderboard will.
    await tester.tap(find.byKey(const Key('admin.champions.photo.u-1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('admin.champions.preview')), findsOneWidget);
    expect(find.byKey(const Key('champion.backdrop.photo')), findsOneWidget);
    expect(
      find.byKey(const Key('admin.champions.spotlight.name.u-1')),
      findsOneWidget,
    );
    expect(server.requests.where((r) => r.method == 'POST'), isEmpty);

    await _scrollTo(tester, find.byKey(const Key('admin.champions.crown')));
    await tester.tap(find.byKey(const Key('admin.champions.crown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تتويج'));
    await tester.pumpAndSettle();

    final http.Request crown = server.requests.firstWhere(
      (r) => r.method == 'POST' && r.url.path == '/admin/champions/m-9',
    );
    expect(jsonDecode(crown.body), <String, Object?>{
      'user_ids': <Object?>['u-1'],
      'force': false,
    });
    final http.Request photo = server.requests.firstWhere(
      (r) => r.url.path == '/admin/champions/m-9/photos/u-1',
    );
    expect(photo.method, 'POST');
    expect(photo.headers['content-type'], startsWith('image/png'));
    expect(photo.bodyBytes, _png);
    // The crowning comes before its picture.
    expect(
      server.requests.indexOf(crown),
      lessThan(server.requests.indexOf(photo)),
    );
    expect(
      find.text(
        'تم التتويج، والاحتفال ظاهر الآن في شاشة المتصدرين، وتم تثبيت المنصة',
      ),
      findsOneWidget,
    );

    // The month now reads as crowned, with the picture to change.
    expect(
      find.byKey(const Key('admin.champions.crownedBanner')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('admin.champions.replacePhoto.u-1')),
      findsOneWidget,
    );
  });

  testWidgets('a month with fixtures left unscored is crowned with force', (
    tester,
  ) async {
    final server = _Server(unscored: 2);
    await _open(tester, server);

    expect(find.byKey(const Key('admin.champions.unscored')), findsOneWidget);
    await tester.tap(find.byKey(const Key('admin.champions.choose.u-1')));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.byKey(const Key('admin.champions.crown')));
    await tester.tap(find.byKey(const Key('admin.champions.crown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تتويج'));
    await tester.pumpAndSettle();

    final http.Request crown = server.requests.firstWhere(
      (r) => r.method == 'POST' && r.url.path == '/admin/champions/m-9',
    );
    expect((jsonDecode(crown.body) as Map<String, Object?>)['force'], true);
    // No picture was picked, so none is sent.
    expect(
      server.requests.where((r) => r.url.path.contains('/photos/')),
      isEmpty,
    );
  });

  testWidgets('a month not over cannot be crowned', (tester) async {
    final server = _Server(ended: false);
    await _open(tester, server);

    expect(find.byKey(const Key('admin.champions.notOver')), findsOneWidget);
    await tester.tap(find.byKey(const Key('admin.champions.choose.u-1')));
    await tester.pumpAndSettle();
    expect(_crownEnabled(tester), isFalse);
  });

  testWidgets('a picture over 512 KB is refused before sending', (
    tester,
  ) async {
    final server = _Server();
    await _open(
      tester,
      server,
      pick: () async =>
          (bytes: Uint8List(championPhotoMaxBytes + 1), mime: 'image/png'),
    );

    await tester.tap(find.byKey(const Key('admin.champions.choose.u-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin.champions.photo.u-1')));
    await tester.pumpAndSettle();

    expect(find.text('الصورة أكبر من 512 ك.ب، اختر صورة أصغر'), findsOneWidget);
    expect(find.byKey(const Key('champion.backdrop.photo')), findsNothing);
  });

  testWidgets('the crowning carries no prize and no prize field exists', (
    tester,
  ) async {
    final server = _Server();
    await _open(tester, server);

    await tester.tap(find.byKey(const Key('admin.champions.choose.u-1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('admin.champions.prize')), findsNothing);
    expect(
      find.byKey(const Key('admin.champions.spotlight.prize.u-1')),
      findsNothing,
    );

    await _scrollTo(tester, find.byKey(const Key('admin.champions.crown')));
    await tester.tap(find.byKey(const Key('admin.champions.crown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تتويج'));
    await tester.pumpAndSettle();

    final http.Request crown = server.requests.firstWhere(
      (r) => r.method == 'POST' && r.url.path == '/admin/champions/m-9',
    );
    expect(
      jsonDecode(crown.body) as Map<String, Object?>,
      isNot(contains('prize')),
    );
  });

  testWidgets('the crowning fixes the podium too', (tester) async {
    final server = _Server();
    await _open(tester, server);

    await tester.tap(find.byKey(const Key('admin.champions.choose.u-1')));
    await tester.pumpAndSettle();
    final Finder crownButton = find.byKey(const Key('admin.champions.crown'));
    await _scrollTo(tester, crownButton);
    await tester.tap(crownButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('تتويج'));
    await tester.pumpAndSettle();

    final http.Request crown = server.requests.firstWhere(
      (r) => r.method == 'POST' && r.url.path == '/admin/champions/m-9',
    );
    expect(
      jsonDecode(crown.body) as Map<String, Object?>,
      isNot(contains('prize')),
    );
    final http.Request podium = server.requests.firstWhere(
      (r) => r.method == 'POST' && r.url.path == '/admin/champions/m-9/podium',
    );
    expect(
      server.requests.indexOf(podium),
      greaterThan(server.requests.indexOf(crown)),
    );
    expect(server.podiumSet, isTrue);
    expect(
      find.text(
        'تم التتويج، والاحتفال ظاهر الآن في شاشة المتصدرين، وتم تثبيت المنصة',
      ),
      findsOneWidget,
    );
  });

  testWidgets('the rehearsal opens the real leaderboard with the champion', (
    tester,
  ) async {
    final server = _Server(ended: false);
    await _open(tester, server);

    await tester.tap(find.byKey(const Key('admin.champions.choose.u-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin.champions.photo.u-1')));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.byKey(const Key('admin.champions.rehearse')));
    await tester.tap(find.byKey(const Key('admin.champions.rehearse')));
    await tester.pumpAndSettle();

    // The very screen the players open, before the month is even over:
    // nothing was sent to the server.
    expect(find.byType(LeaderboardsScreen), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('leaderboards.champion.name.u-1')))
          .data,
      'Ahmad',
    );
    expect(find.byKey(const Key('champion.backdrop.photo')), findsWidgets);
    expect(server.requests.where((r) => r.method == 'POST'), isEmpty);
  });

  testWidgets('a crowned month shows its picture button under the real theme', (
    tester,
  ) async {
    final server = _Server()..crowned = true;
    await _open(tester, server, realTheme: true);

    // The app's theme gives every outlined button an unbounded minimum
    // width; inside a row that threw and drew nothing.
    expect(tester.takeException(), isNull);
    final Finder button = find.byKey(
      const Key('admin.champions.replacePhoto.u-1'),
    );
    expect(button, findsOneWidget);
    final Size size = tester.getSize(button);
    expect(size.width.isFinite, isTrue);
    expect(size.width, lessThanOrEqualTo(360));
  });

  testWidgets('a crowned month: the picture button reads its champion '
      '(script 272)', (tester) async {
    final handle = tester.ensureSemantics();
    try {
      final server = _Server()..crowned = true;
      await _open(tester, server);

      final Finder button = find.byKey(
        const Key('admin.champions.replacePhoto.u-1'),
      );
      await _scrollTo(tester, button);
      expect(tester.getSemantics(button).label, endsWith(': Ahmad'));
    } finally {
      handle.dispose();
    }
  });

  testWidgets('a crowned month: the podium is fixed by the server, then '
      'its picture is added, and the preview shows it', (tester) async {
    final server = _Server()..crowned = true;
    await _open(tester, server);

    final Finder set = find.byKey(const Key('admin.champions.podium.set'));
    await _scrollTo(tester, set);
    await tester.tap(set);
    await tester.pumpAndSettle();

    expect(
      server.requests.where(
        (r) =>
            r.method == 'POST' && r.url.path == '/admin/champions/m-9/podium',
      ),
      hasLength(1),
    );
    expect(set, findsNothing);
    final Finder row = find.byKey(const Key('admin.champions.podium.2'));
    await _scrollTo(tester, row);
    expect(find.textContaining('Sara'), findsWidgets);

    final Finder photo = find.byKey(
      const Key('admin.champions.podium.2.photo'),
    );
    await _scrollTo(tester, photo);
    await tester.tap(photo);
    await tester.pumpAndSettle();
    expect(
      server.requests.where(
        (r) => r.url.path == '/admin/champions/m-9/photos/u-2',
      ),
      hasLength(1),
    );

    final Finder podiumName = find.byKey(
      const Key('admin.champions.spotlight.podium.2.name'),
    );
    await _scrollTo(tester, podiumName);
    expect(tester.widget<Text>(podiumName).data, 'Sara');
  });

  test('the picture type is read from its bytes', () {
    expect(championPhotoMime(_png), 'image/png');
    expect(
      championPhotoMime(const <int>[0xFF, 0xD8, 0xFF, 0xE0]),
      'image/jpeg',
    );
    expect(
      championPhotoMime(ascii.encode('RIFF\u0000\u0000\u0000\u0000WEBPVP8 ')),
      'image/webp',
    );
    expect(championPhotoMime(const <int>[1, 2, 3, 4]), isNull);
  });
}
