// NK421_02
/// Script 421: the owner's week-champion tab through the real section, its
/// real providers and the real `AdminApi`, over the auth harness's fake
/// server: the latest weeks are listed with where each stands, a week's board
/// is drawn as the server ranked it, only the players level for the crown can
/// be chosen (one of them), the crowning needs a reason, the preview is the
/// week tab's own spotlight, and the crowning then the picture reach the
/// server with their values. A crowned week is final: only its pictures
/// change. The tab is the owner's alone: any other admin sees two tabs and
/// sends nothing for the third. Also drawn at 360px with text x2.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/admin/admin_shell.dart';
import 'package:mobile/features/admin/screens/sections/champion_admin_section.dart';
import 'package:mobile/features/admin/screens/sections/week_champion_admin_section.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';
import '../../support/tap_targets.dart';

/// A 1x1 transparent PNG.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

const String _over = '2026-11-30';
const String _current = '2026-12-07';

const AuthenticatedUserDto _owner = AuthenticatedUserDto(
  userId: 'u-owner-id',
  role: 'admin',
  status: 'active',
  email: 'owner@example.com',
  isOwner: true,
);

const AuthenticatedUserDto _otherAdmin = AuthenticatedUserDto(
  userId: 'u-admin',
  role: 'admin',
  status: 'active',
  email: 'suleiman@example.com',
);

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: const {'content-type': 'application/json'},
);

final class _Server {
  _Server({
    this.me = _owner,
    this.isOver = true,
    this.waiting = 0,
    this.rescore = 0,
    this.crowned = false,
    this.failCrown = false,
    this.failWeeks = 0,
  });

  final AuthenticatedUserDto me;
  final bool isOver;
  final int waiting;
  final int rescore;
  final bool failCrown;

  /// How many answers to `/owner/weeks` are a 503 before the real one.
  int failWeeks;

  /// Whether the week stands crowned (the server's, or after the crowning).
  bool crowned;

  final List<http.Request> requests = <http.Request>[];

  Map<String, Object?> _champion() => <String, Object?>{
    'user_id': 'u-1',
    'display_name': 'Ahmad',
    'points': 30,
    'exact_count': 3,
    'decided_count': 12,
    'source': 'owner',
    'crowned_at': '2026-12-07T09:00:00.000Z',
    'crowned_by': 'u-owner-id',
    'reason': 'الأقدم حساباً',
  };

  Map<String, Object?> _third() => <String, Object?>{
    'place': 3,
    'user_id': 'u-3',
    'display_name': 'Omar',
    'points': 20,
    'exact_count': 1,
    'decided_count': 12,
  };

  List<Map<String, Object?>> _weeksList() => <Map<String, Object?>>[
    <String, Object?>{
      'week': _current,
      'starts_at': '2026-12-06T21:00:00.000Z',
      'ends_at': '2026-12-13T21:00:00.000Z',
      'is_over': false,
      'podium': <Object?>[],
    },
    <String, Object?>{
      'week': _over,
      'starts_at': '2026-11-29T21:00:00.000Z',
      'ends_at': '2026-12-06T21:00:00.000Z',
      'is_over': isOver,
      if (crowned) 'champion': _champion(),
      'podium': crowned ? <Object?>[_third()] : <Object?>[],
    },
  ];

  Map<String, Object?> _detail() => <String, Object?>{
    'schema_version': 1,
    'week': _over,
    'starts_at': '2026-11-29T21:00:00.000Z',
    'ends_at': '2026-12-06T21:00:00.000Z',
    'is_over': isOver,
    'state': <String, Object?>{
      'fixtures': 12,
      'waiting': waiting,
      'skipped': 1,
      'rescore': rescore,
      if (waiting > 0) 'waiting_names': 'A × B',
    },
    if (crowned) 'champion': _champion(),
    'history': crowned ? <Object?>[_champion()] : <Object?>[],
    'podium': crowned ? <Object?>[_third()] : <Object?>[],
    'board': <Map<String, Object?>>[
      _line(1, 'u-1', 'Ahmad', 30, 3),
      _line(1, 'u-2', 'Sara', 30, 3),
      _line(3, 'u-3', 'Omar', 20, 1),
    ],
    'leader_count': 2,
  };

  Map<String, Object?> _line(
    int rank,
    String id,
    String name,
    int points,
    int exact,
  ) => <String, Object?>{
    'rank': rank,
    'user_id': id,
    'display_name': name,
    'points': points,
    'exact_count': exact,
    'outcome_count': 4,
    'decided_count': 12,
    'fixtures_scored': 12,
    'prior_points': 10,
  };

  Future<http.Response> handle(http.Request request) async {
    requests.add(request);
    final String path = request.url.path;
    if (path == '/owner/weeks' && request.method == 'GET') {
      if (failWeeks > 0) {
        failWeeks--;
        return errorEnvelope(503, 'owner.weeks_unavailable', 'unavailable');
      }
      return _json(<String, Object?>{
        'schema_version': 1,
        'weeks': _weeksList(),
      });
    }
    if (path == '/owner/weeks/$_over' && request.method == 'GET') {
      return _json(_detail());
    }
    if (path == '/owner/weeks/$_over/crown' && request.method == 'POST') {
      if (failCrown) {
        return errorEnvelope(409, 'week.already_crowned', 'crowned');
      }
      crowned = true;
      return _json(_detail());
    }
    if (path.startsWith('/owner/weeks/$_over/photos/')) {
      return _json(_detail());
    }
    if (path == '/months' || path == '/me/active-seasons') {
      return _json(<Object?>[]);
    }
    if (path == '/champions' || path == '/cup-champions') {
      return _json(<String, Object?>{
        'schema_version': 1,
        'champions': <Object?>[],
      });
    }
    if (path == '/weeks') {
      return _json(<String, Object?>{
        'schema_version': 1,
        'champions': <Object?>[],
        'podium': <Object?>[],
      });
    }
    return okMe(me);
  }

  List<http.Request> toOwnerWeeks() => <http.Request>[
    for (final http.Request r in requests)
      if (r.url.path.startsWith('/owner/weeks')) r,
  ];

  List<http.Request> posts() => <http.Request>[
    for (final http.Request r in requests)
      if (r.method == 'POST') r,
  ];
}

Future<void> _open(
  WidgetTester tester,
  _Server server, {
  Widget? home,
  ChampionPhotoPicker? pick,
  double textScale = 1.0,
}) async {
  const Size size = Size(1080, 2400);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
  final harness = buildAuthHarness(server.handle, seedToken: 'admin-jwt');
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      retry: (retryCount, error) => null,
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body:
              home ??
              WeekChampionAdminSection(
                pickPhoto: pick ?? () async => (bytes: _png, mime: 'image/png'),
              ),
        ),
      ),
    ),
  );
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

Future<void> _selectOverWeek(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('admin.weekChampion.week.$_over')));
  await tester.pumpAndSettle();
}

Future<void> _writeReason(WidgetTester tester, String text) async {
  await _scrollTo(tester, find.byKey(const Key('admin.weekChampion.reason')));
  await tester.enterText(
    find.descendant(
      of: find.byKey(const Key('admin.weekChampion.reason')),
      matching: find.byType(TextField),
    ),
    text,
  );
  await tester.pumpAndSettle();
}

Checkbox _box(WidgetTester tester, String userId) => tester.widget<Checkbox>(
  find.byKey(Key('admin.weekChampion.choose.$userId')),
);

/// Whether the crowning button can be pressed.
bool _crownEnabled(WidgetTester tester) =>
    tester
        .widget<FilledButton>(
          find.descendant(
            of: find.byKey(const Key('admin.weekChampion.crown')),
            matching: find.byType(FilledButton),
          ),
        )
        .onPressed !=
    null;

void main() {
  testWidgets('lists the latest weeks with where each stands', (tester) async {
    final server = _Server();
    await _open(tester, server);

    expect(
      find.byKey(const Key('admin.weekChampion.week.$_current')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('admin.weekChampion.week.$_over')),
      findsOneWidget,
    );
    expect(find.text('جارٍ'), findsOneWidget);
    expect(find.text('انتهى ولم يُتوَّج'), findsOneWidget);
    // Nothing of a week is asked until the owner picks it.
    expect(server.toOwnerWeeks().map((http.Request r) => r.url.path), <String>[
      '/owner/weeks',
    ]);
  });

  testWidgets('a failure of the list is an error with a retry', (tester) async {
    final server = _Server(failWeeks: 1);
    await _open(tester, server);

    expect(
      find.byKey(const Key('admin.weekChampion.weeksError')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('admin.weekChampion.week.$_over')),
      findsNothing,
    );

    await tester.tap(find.byKey(const Key('admin.weekChampion.weeksRetry')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('admin.weekChampion.weeksError')),
      findsNothing,
    );
    expect(
      find.byKey(const Key('admin.weekChampion.week.$_over')),
      findsOneWidget,
    );
  });

  testWidgets('choose one leader, write the reason, preview, crown', (
    tester,
  ) async {
    final server = _Server();
    await _open(tester, server);
    await _selectOverWeek(tester);

    // The week's board as the server ranked it: the two level for the crown
    // can be chosen, the third place cannot.
    expect(
      find.byKey(const Key('admin.weekChampion.candidate.u-1')),
      findsOneWidget,
    );
    expect(_box(tester, 'u-1').onChanged, isNotNull);
    expect(_box(tester, 'u-2').onChanged, isNotNull);
    expect(_box(tester, 'u-3').onChanged, isNull);
    expect(
      find.descendant(
        of: find.byKey(const Key('admin.weekChampion.candidate.u-1')),
        matching: find.textContaining('\u200E25%'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('admin.weekChampion.hint')), findsOneWidget);
    expect(find.textContaining('تعادل 2 على الصدارة'), findsOneWidget);
    expect(find.byKey(const Key('admin.weekChampion.skipped')), findsOneWidget);
    await _scrollTo(tester, find.byKey(const Key('admin.weekChampion.crown')));
    expect(_crownEnabled(tester), isFalse);

    await _scrollTo(
      tester,
      find.byKey(const Key('admin.weekChampion.choose.u-1')),
    );
    await tester.tap(find.byKey(const Key('admin.weekChampion.choose.u-1')));
    await tester.pumpAndSettle();
    expect(_box(tester, 'u-1').value, isTrue);
    // A reason is mandatory: chosen, but still no crowning.
    await _scrollTo(tester, find.byKey(const Key('admin.weekChampion.crown')));
    expect(_crownEnabled(tester), isFalse);

    // One player only: choosing the other moves the choice.
    await _scrollTo(
      tester,
      find.byKey(const Key('admin.weekChampion.choose.u-2')),
    );
    await tester.tap(find.byKey(const Key('admin.weekChampion.choose.u-2')));
    await tester.pumpAndSettle();
    expect(_box(tester, 'u-1').value, isFalse);
    expect(_box(tester, 'u-2').value, isTrue);
    await _scrollTo(
      tester,
      find.byKey(const Key('admin.weekChampion.choose.u-1')),
    );
    await tester.tap(find.byKey(const Key('admin.weekChampion.choose.u-1')));
    await tester.pumpAndSettle();
    expect(_box(tester, 'u-1').value, isTrue);
    expect(_box(tester, 'u-2').value, isFalse);

    // The picture stays on the device until the crowning.
    await _scrollTo(
      tester,
      find.byKey(const Key('admin.weekChampion.photo.u-1')),
    );
    await tester.tap(find.byKey(const Key('admin.weekChampion.photo.u-1')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('admin.weekChampion.photoNote')),
      findsOneWidget,
    );

    await _writeReason(tester, '  الأقدم حساباً  ');
    await _scrollTo(
      tester,
      find.byKey(const Key('admin.weekChampion.preview')),
    );
    // The preview is the week tab's own spotlight.
    expect(
      find.byKey(const Key('admin.weekChampion.spotlight.name')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<Text>(
            find.byKey(const Key('admin.weekChampion.spotlight.name')),
          )
          .data,
      'Ahmad',
    );
    expect(server.posts(), isEmpty);

    await _scrollTo(tester, find.byKey(const Key('admin.weekChampion.crown')));
    expect(_crownEnabled(tester), isTrue);
    await tester.tap(find.byKey(const Key('admin.weekChampion.crown')));
    await tester.pumpAndSettle();
    expect(server.posts(), isEmpty, reason: 'nothing before the confirmation');
    await tester.tap(find.text('تتويج'));
    await tester.pumpAndSettle();

    final http.Request crown = server.requests.firstWhere(
      (r) => r.method == 'POST' && r.url.path == '/owner/weeks/$_over/crown',
    );
    expect(jsonDecode(crown.body), <String, Object?>{
      'user_id': 'u-1',
      'reason': 'الأقدم حساباً',
    });
    final http.Request photo = server.requests.firstWhere(
      (r) => r.url.path == '/owner/weeks/$_over/photos/u-1',
    );
    expect(photo.method, 'POST');
    expect(photo.headers['content-type'], startsWith('image/png'));
    expect(photo.bodyBytes, _png);
    // The crowning comes before its picture.
    expect(
      server.requests.indexOf(crown),
      lessThan(server.requests.indexOf(photo)),
    );
    // A manual crowning fixes no podium: nothing else is sent.
    expect(server.posts(), hasLength(2));
    expect(
      find.text('تم التتويج، والاحتفال ظاهر الآن في تبويب «الأسبوع»'),
      findsOneWidget,
    );

    // The week now reads as crowned, final, with the pictures to change.
    expect(
      find.byKey(const Key('admin.weekChampion.crownedBanner')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('admin.weekChampion.crown')), findsNothing);
    expect(find.byKey(const Key('admin.weekChampion.reason')), findsNothing);
    expect(
      find.byKey(const Key('admin.weekChampion.replacePhoto.u-1')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('admin.weekChampion.podium.3.photo')),
      findsOneWidget,
    );
  });

  testWidgets('a crowning without a picture sends none', (tester) async {
    final server = _Server();
    await _open(tester, server);
    await _selectOverWeek(tester);
    await _scrollTo(
      tester,
      find.byKey(const Key('admin.weekChampion.choose.u-2')),
    );
    await tester.tap(find.byKey(const Key('admin.weekChampion.choose.u-2')));
    await tester.pumpAndSettle();
    await _writeReason(tester, 'قرار المالك');
    await _scrollTo(tester, find.byKey(const Key('admin.weekChampion.crown')));
    await tester.tap(find.byKey(const Key('admin.weekChampion.crown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تتويج'));
    await tester.pumpAndSettle();

    expect(
      server.requests.where((r) => r.url.path.contains('/photos/')),
      isEmpty,
    );
    final http.Request crown = server.requests.firstWhere(
      (r) => r.method == 'POST' && r.url.path == '/owner/weeks/$_over/crown',
    );
    expect((jsonDecode(crown.body) as Map<String, Object?>)['user_id'], 'u-2');
  });

  testWidgets('a reason of more than 500 characters is not accepted', (
    tester,
  ) async {
    final server = _Server();
    await _open(tester, server);
    await _selectOverWeek(tester);
    await _scrollTo(
      tester,
      find.byKey(const Key('admin.weekChampion.choose.u-1')),
    );
    await tester.tap(find.byKey(const Key('admin.weekChampion.choose.u-1')));
    await tester.pumpAndSettle();

    await _writeReason(tester, 'ا' * 501);
    expect(find.text('501 / 500'), findsOneWidget);
    await _scrollTo(tester, find.byKey(const Key('admin.weekChampion.crown')));
    expect(_crownEnabled(tester), isFalse);

    await _writeReason(tester, 'ا' * 500);
    await _scrollTo(tester, find.byKey(const Key('admin.weekChampion.crown')));
    expect(_crownEnabled(tester), isTrue);
    expect(server.posts(), isEmpty);
  });

  testWidgets('a week not over cannot be crowned', (tester) async {
    final server = _Server(isOver: false);
    await _open(tester, server);
    await _selectOverWeek(tester);

    expect(find.byKey(const Key('admin.weekChampion.notOver')), findsOneWidget);
    expect(_box(tester, 'u-1').onChanged, isNull);
    await _scrollTo(tester, find.byKey(const Key('admin.weekChampion.crown')));
    expect(_crownEnabled(tester), isFalse);
  });

  testWidgets('matches without a result or points to come are told', (
    tester,
  ) async {
    final server = _Server(waiting: 2, rescore: 1);
    await _open(tester, server);
    await _selectOverWeek(tester);

    expect(find.byKey(const Key('admin.weekChampion.waiting')), findsOneWidget);
    expect(find.text('A × B'), findsOneWidget);
    expect(find.byKey(const Key('admin.weekChampion.rescore')), findsOneWidget);
    // They are told, not forbidden: the server decides who may be crowned.
    expect(_box(tester, 'u-1').onChanged, isNotNull);
  });

  testWidgets('the server refusing the crowning is shown, nothing is kept', (
    tester,
  ) async {
    final server = _Server(failCrown: true);
    await _open(tester, server);
    await _selectOverWeek(tester);
    await _scrollTo(
      tester,
      find.byKey(const Key('admin.weekChampion.choose.u-1')),
    );
    await tester.tap(find.byKey(const Key('admin.weekChampion.choose.u-1')));
    await tester.pumpAndSettle();
    await _writeReason(tester, 'سبب');
    await _scrollTo(tester, find.byKey(const Key('admin.weekChampion.crown')));
    await tester.tap(find.byKey(const Key('admin.weekChampion.crown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تتويج'));
    await tester.pumpAndSettle();

    expect(
      server.requests.where((r) => r.url.path.contains('/photos/')),
      isEmpty,
    );
    expect(
      find.byKey(const Key('admin.weekChampion.crownedBanner')),
      findsNothing,
    );
  });

  testWidgets('a crowned week changes only its pictures', (tester) async {
    final server = _Server(crowned: true);
    await _open(tester, server);

    expect(find.text('متوَّج: Ahmad'), findsOneWidget);
    await _selectOverWeek(tester);

    expect(
      find.byKey(const Key('admin.weekChampion.crownedBanner')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('admin.weekChampion.crowned.u-1')),
      findsOneWidget,
    );
    expect(find.text('توّجه المالك: الأقدم حساباً'), findsOneWidget);
    expect(find.byKey(const Key('admin.weekChampion.crown')), findsNothing);
    expect(
      find.byKey(const Key('admin.weekChampion.choose.u-1')),
      findsNothing,
    );

    await _scrollTo(
      tester,
      find.byKey(const Key('admin.weekChampion.podium.3.photo')),
    );
    await tester.tap(
      find.byKey(const Key('admin.weekChampion.podium.3.photo')),
    );
    await tester.pumpAndSettle();

    final http.Request photo = server.requests.firstWhere(
      (r) => r.url.path == '/owner/weeks/$_over/photos/u-3',
    );
    expect(photo.method, 'POST');
    expect(photo.bodyBytes, _png);
    expect(find.text('تم حفظ الصورة'), findsOneWidget);
  });

  testWidgets('a picture over 512 KB is refused before anything is sent', (
    tester,
  ) async {
    final server = _Server(crowned: true);
    await _open(
      tester,
      server,
      pick: () async =>
          (bytes: Uint8List(championPhotoMaxBytes + 1), mime: 'image/png'),
    );
    await _selectOverWeek(tester);
    await _scrollTo(
      tester,
      find.byKey(const Key('admin.weekChampion.replacePhoto.u-1')),
    );
    await tester.tap(
      find.byKey(const Key('admin.weekChampion.replacePhoto.u-1')),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('512'), findsOneWidget);
    expect(server.posts(), isEmpty);
  });

  testWidgets('the owner finds the week tab third in the hub', (tester) async {
    final server = _Server();
    await _open(tester, server, home: const AdminChampionsSection());

    expect(find.byKey(const Key('admin.champions.tab.2')), findsOneWidget);
    expect(
      tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(const Key('admin.champions.tab.2')),
              matching: find.byType(Text),
            ),
          )
          .data,
      'بطل الأسبوع',
    );
    expect(server.toOwnerWeeks(), isEmpty);

    await tester.tap(find.byKey(const Key('admin.champions.tab.2')));
    await tester.pumpAndSettle();

    expect(server.toOwnerWeeks(), isNotEmpty);
    expect(find.byKey(const Key('admin.weekChampion.list')), findsOneWidget);
  });

  testWidgets('an admin without a seat sees two tabs and sends nothing', (
    tester,
  ) async {
    final server = _Server(me: _otherAdmin);
    await _open(tester, server, home: const AdminChampionsSection());

    expect(find.byKey(const Key('admin.champions.tab.0')), findsOneWidget);
    expect(find.byKey(const Key('admin.champions.tab.1')), findsOneWidget);
    expect(find.byKey(const Key('admin.champions.tab.2')), findsNothing);
    expect(find.text('بطل الأسبوع'), findsNothing);
    expect(find.byKey(const Key('admin.weekChampion.list')), findsNothing);
    expect(server.toOwnerWeeks(), isEmpty);
  });

  testWidgets('fits a 360px phone at text x2', (tester) async {
    final server = _Server(crowned: true, waiting: 2);
    await _open(tester, server, textScale: 2.0);
    await _selectOverWeek(tester);

    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const Key('admin.weekChampion.crownedBanner')),
      findsOneWidget,
    );
    await _scrollTo(
      tester,
      find.byKey(const Key('admin.weekChampion.preview')),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the board fits a 360px phone at text x2 before the crowning', (
    tester,
  ) async {
    final server = _Server(waiting: 2, rescore: 1);
    await _open(tester, server, textScale: 2.0);
    await _selectOverWeek(tester);
    await _scrollTo(
      tester,
      find.byKey(const Key('admin.weekChampion.choose.u-1')),
    );
    await tester.tap(find.byKey(const Key('admin.weekChampion.choose.u-1')));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.byKey(const Key('admin.weekChampion.auto')));

    expect(tester.takeException(), isNull);
  });
}
