/// A long name in the compact group table takes a second line instead of
/// being cut (NKtop01e).
library;

import 'dart:convert';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/h2h/h2h_screen.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';

const String _longName = 'سلطان محمد';

H2hStandingDto _line(int rank, String id, String name, {required bool me}) =>
    H2hStandingDto(
      rank: rank,
      userId: id,
      displayName: name,
      played: 0,
      won: 0,
      drawn: 0,
      lost: 0,
      leaguePoints: 0,
      pointsFor: 0,
      exactCount: 0,
      form: const <String>[],
      isMe: me,
    );

void main() {
  testWidgets('a long name is whole on a 360px phone', (tester) async {
    final MyH2hLeagueDto league = MyH2hLeagueDto(
      state: 'open',
      monthStart: '2026-10-01',
      startsOn: '2026-11-01',
      isPilot: true,
      division: 1,
      groupIndex: 0,
      myRank: 2,
      promotionZone: 0,
      relegationZone: 0,
      daysLeft: 21,
      standings: <H2hStandingDto>[
        _line(1, 'u-a', _longName, me: false),
        _line(2, 'u-me', 'أنا', me: true),
      ],
      rounds: const <H2hRoundViewDto>[],
    );
    final harness = buildAuthHarness((http.Request request) async {
      if (request.url.path == '/me/h2h-league') {
        return http.Response(
          jsonEncode(league.toJson()),
          200,
          headers: const {'content-type': 'application/json'},
        );
      }
      return http.Response('not found', 404);
    }, seedToken: 'jwt');
    addTearDown(harness.dispose);
    tester.view.physicalSize = const Size(360, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: harness.overrides,
        retry: (retryCount, error) => null,
        child: MaterialApp(
          theme: AppTheme.dark,
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const H2hScreen(initialSection: 1),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('h2h.table.compact')), findsOneWidget);
    final Finder name = find.descendant(
      of: find.byKey(const Key('h2h.standing.u-a')),
      matching: find.text(_longName),
    );
    expect(name, findsOneWidget);
    expect(
      tester.renderObject<RenderParagraph>(name).didExceedMaxLines,
      isFalse,
    );
  });
}
