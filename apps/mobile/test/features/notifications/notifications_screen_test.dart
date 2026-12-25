/// Widget tests for [NotificationsScreen] over the real [NotificationsApi] and
/// the real [ApiTransport], with only the socket faked ([buildAuthHarness]'s
/// `MockClient`). An announcement whose body carries an https address must
/// show it as a link that opens exactly that address when tapped; text with
/// no such address, or with a plain http one, must open nothing -- so a screen
/// that stopped linking, linked the wrong span, or opened an unsafe address
/// fails here.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/format/timestamps.dart';
import 'package:mobile/features/moderation/blocked_players.dart';
import 'package:mobile/features/notifications/notifications_screen.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';

const String _inboxPath = '/notifications';
const String _link = 'https://links.nukhbaa.app/';
const Key _bodyKey = Key('notifications.body.n1');
const Key _labelKey = Key('notifications.label.n1');
const Key _toggleKey = Key('notifications.bodyToggle.n1');
const Key _chipKey = Key('notifications.source.n1.0');

/// Twelve short lines, then the address: the fold hides the address.
final String _longBody = <String>[
  for (int i = 0; i < 12; i++) 'سطر من الإعلان',
  _link,
].join('\n');

RenderParagraph _paragraph(WidgetTester tester) =>
    tester.renderObject<RenderParagraph>(
      find.descendant(
        of: find.byKey(_bodyKey),
        matching: find.byType(RichText),
      ),
    );

http.Response _inbox(String body) => http.Response(
  jsonEncode(<String, Object?>{
    'schema_version': 2,
    'recipient_id': 'u1',
    'unread_count': 1,
    'notifications': <Object?>[
      <String, Object?>{
        'schema_version': 2,
        'id': 'n1',
        'recipient_id': 'u1',
        'kind': 'admin_announcement',
        'read': false,
        'created_at': '2026-10-03T19:51:00Z',
        'announcement_id': 'a1',
        'title': 'Alert',
        'body': body,
      },
    ],
  }),
  200,
  headers: const {'content-type': 'application/json'},
);

http.Response _reactionInbox(String? actorName) => http.Response(
  jsonEncode(<String, Object?>{
    'schema_version': 3,
    'recipient_id': 'u1',
    'unread_count': 1,
    'notifications': <Object?>[
      <String, Object?>{
        'schema_version': 3,
        'id': 'n1',
        'recipient_id': 'u1',
        'kind': 'prediction_reaction',
        'read': false,
        'created_at': '2026-10-03T19:51:00Z',
        'actor_user_id': 'u2',
        'fixture_id': 'f1',
        'actor_name': ?actorName,
      },
    ],
  }),
  200,
  headers: const {'content-type': 'application/json'},
);

/// Shows the inbox with one announcement carrying [body]; the returned list
/// collects every address the screen hands to the system.
Future<List<Uri>> _pumpInbox(WidgetTester tester, String body) =>
    _pumpResponse(tester, () => _inbox(body));

/// Shows the inbox with one `prediction_reaction` row; a null [actorName]
/// leaves `actor_name` out of the row, as the server does.
Future<List<Uri>> _pumpReaction(
  WidgetTester tester, {
  String? actorName,
  Map<String, String> blocked = const <String, String>{},
  double textScale = 1,
  double width = 1080,
}) => _pumpResponse(
  tester,
  () => _reactionInbox(actorName),
  blocked: blocked,
  textScale: textScale,
  width: width,
);

Future<List<Uri>> _pumpResponse(
  WidgetTester tester,
  http.Response Function() inbox, {
  Map<String, String> blocked = const <String, String>{},
  double textScale = 1,
  double width = 1080,
}) async {
  final List<Uri> opened = <Uri>[];
  final harness = buildAuthHarness((request) async {
    if (request.url.path == _inboxPath) return inbox();
    return http.Response('not found', 404);
  }, seedToken: 'jwt');
  addTearDown(harness.dispose);
  tester.view.physicalSize = Size(width, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...harness.overrides,
        blockedPlayersStoreProvider.overrideWithValue(
          InMemoryBlockedPlayersStore(blocked),
        ),
        notificationLinkOpenerProvider.overrideWithValue((Uri uri) async {
          opened.add(uri);
          return true;
        }),
      ],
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
        home: const NotificationsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return opened;
}

void main() {
  testWidgets('tapping the channel link opens exactly that address', (
    tester,
  ) async {
    final List<Uri> opened = await _pumpInbox(
      tester,
      '\u062a\u0627\u0628\u0639 \u0642\u0646\u0627\u0629 \u0646\u062e\u0628\u0629:\n$_link\n\u0644\u0627 \u062a\u0646\u062a\u0638\u0631.',
    );

    await tester.tapOnText(find.textRange.ofSubstring(_link));

    expect(opened, <Uri>[Uri.parse(_link)]);
  });

  testWidgets('a full stop after the address is not part of the link', (
    tester,
  ) async {
    final List<Uri> opened = await _pumpInbox(
      tester,
      '\u0627\u0644\u0631\u0627\u0628\u0637: $_link.',
    );

    await tester.tapOnText(find.textRange.ofSubstring(_link));

    expect(opened, <Uri>[Uri.parse(_link)]);
  });

  testWidgets('an Arabic comma right after the address ends the link', (
    tester,
  ) async {
    final List<Uri> opened = await _pumpInbox(
      tester,
      '\u0627\u0644\u0631\u0627\u0628\u0637 $_link\u060c \u0634\u0643\u0631\u0627',
    );

    await tester.tapOnText(find.textRange.ofSubstring(_link));

    expect(opened, <Uri>[Uri.parse(_link)]);
  });

  testWidgets('a body with no address opens nothing when tapped', (
    tester,
  ) async {
    final List<Uri> opened = await _pumpInbox(
      tester,
      '\u0645\u0628\u0627\u0631\u0627\u0629 \u0628\u0644\u0627 \u0631\u0627\u0628\u0637',
    );

    await tester.tap(find.byKey(_bodyKey));

    expect(opened, isEmpty);
  });

  testWidgets('a plain http address is shown but never opened', (tester) async {
    final List<Uri> opened = await _pumpInbox(
      tester,
      '\u0627\u0641\u062a\u062d http://example.com/x \u0627\u0644\u0622\u0646',
    );

    await tester.tap(find.byKey(_bodyKey));

    expect(opened, isEmpty);
  });

  testWidgets('a nukhbaa.app address gets a source chip with the logo', (
    tester,
  ) async {
    final List<Uri> opened = await _pumpInbox(
      tester,
      'حدّث التطبيق: https://nukhbaa.app',
    );
    final Finder chip = find.byKey(const Key('notifications.source.n1.0'));

    expect(chip, findsOneWidget);
    expect(
      find.descendant(of: chip, matching: find.byType(Image)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: chip, matching: find.text('nukhbaa.app')),
      findsOneWidget,
    );

    await tester.tap(chip);

    expect(opened, <Uri>[Uri.parse('https://nukhbaa.app')]);
  });

  testWidgets('the same address twice gets one chip', (tester) async {
    await _pumpInbox(tester, '$_link و $_link');

    expect(find.byKey(const Key('notifications.source.n1.0')), findsOneWidget);
    expect(find.byKey(const Key('notifications.source.n1.1')), findsNothing);
  });

  testWidgets('another site gets the link icon, not the logo', (tester) async {
    await _pumpInbox(tester, 'https://example.com/x');
    final Finder chip = find.byKey(const Key('notifications.source.n1.0'));

    expect(chip, findsOneWidget);
    expect(
      find.descendant(of: chip, matching: find.byIcon(Icons.link)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: chip, matching: find.byType(Image)),
      findsNothing,
    );
  });

  testWidgets('a body with no https address has no chip', (tester) async {
    await _pumpInbox(tester, 'افتح http://example.com/x الآن');

    expect(find.byKey(const Key('notifications.source.n1.0')), findsNothing);
  });

  testWidgets('a reaction row names the player who reacted', (tester) async {
    await _pumpReaction(tester, actorName: 'أحمد');

    expect(
      tester.widget<Text>(find.byKey(_labelKey)).data,
      'أحمد تفاعل مع توقعك. اضغط لترى جدول التوقعات.',
    );
  });

  testWidgets('a reaction row without a name keeps the generic text', (
    tester,
  ) async {
    await _pumpReaction(tester);

    expect(
      tester.widget<Text>(find.byKey(_labelKey)).data,
      'لاعب تفاعل مع توقعك. اضغط لترى جدول التوقعات.',
    );
  });

  testWidgets('a blank name counts as no name', (tester) async {
    await _pumpReaction(tester, actorName: '   ');

    expect(
      tester.widget<Text>(find.byKey(_labelKey)).data,
      'لاعب تفاعل مع توقعك. اضغط لترى جدول التوقعات.',
    );
  });

  testWidgets('a player this phone blocked shows as blocked', (tester) async {
    await _pumpReaction(
      tester,
      actorName: 'Sara',
      blocked: const <String, String>{'sara': 'Sara'},
    );

    expect(
      tester.widget<Text>(find.byKey(_labelKey)).data,
      '$blockedPlayerLabel تفاعل مع توقعك. اضغط لترى جدول التوقعات.',
    );
    expect(find.textContaining('Sara'), findsNothing);
  });

  testWidgets('the block matches the name whatever its case and spaces', (
    tester,
  ) async {
    await _pumpReaction(
      tester,
      actorName: '  SARA  ',
      blocked: const <String, String>{'sara': 'Sara'},
    );

    expect(
      tester.widget<Text>(find.byKey(_labelKey)).data,
      '$blockedPlayerLabel تفاعل مع توقعك. اضغط لترى جدول التوقعات.',
    );
  });

  testWidgets('a long body folds, opens and folds again', (tester) async {
    final List<Uri> opened = await _pumpInbox(tester, _longBody);

    expect(_paragraph(tester).maxLines, 4);
    expect(_paragraph(tester).didExceedMaxLines, isTrue);
    // The folded address is still one tap away, on its chip.
    await tester.tap(find.byKey(_chipKey));
    expect(opened, <Uri>[Uri.parse(_link)]);

    await tester.tap(find.byKey(_toggleKey));
    await tester.pumpAndSettle();
    expect(_paragraph(tester).maxLines, isNull);
    expect(_paragraph(tester).didExceedMaxLines, isFalse);

    await tester.tap(find.byKey(_toggleKey));
    await tester.pumpAndSettle();
    expect(_paragraph(tester).maxLines, 4);
  });

  testWidgets('a short body has no more button', (tester) async {
    await _pumpInbox(tester, 'إعلان قصير');

    expect(find.byKey(_toggleKey), findsNothing);
    expect(_paragraph(tester).maxLines, isNull);
  });

  testWidgets('a long body folds at 360px and text x2 without overflow', (
    tester,
  ) async {
    await _pumpResponse(
      tester,
      () => _inbox(_longBody),
      textScale: 2,
      width: 360,
    );

    expect(find.byKey(_toggleKey), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the date reads as the other screens write it', (tester) async {
    await _pumpInbox(tester, 'إعلان قصير');
    final Finder date = find.byKey(const Key('notifications.createdAt.n1'));
    final String shown = tester.widget<Text>(date).data!;

    expect(
      shown,
      formatDayAndTime(tester.element(date), '2026-10-03T19:51:00Z'),
    );
    expect(shown, isNot(contains('2026')));
  });

  testWidgets('a long name wraps at 360px and text x2 without overflow', (
    tester,
  ) async {
    const String name = 'Player with a rather long display name for a phone';
    await _pumpReaction(tester, actorName: name, textScale: 2, width: 360);

    expect(
      tester.widget<Text>(find.byKey(_labelKey)).data,
      '$name تفاعل مع توقعك. اضغط لترى جدول التوقعات.',
    );
    expect(tester.takeException(), isNull);
  });
}
