// NKwag04
/// What the invitation says by the league's system, and the card that
/// welcomes a WhatsApp predictions group on the screen of a player with no
/// league (wag04).
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/groups/create_group_screen.dart';
import 'package:mobile/features/groups/league_invite.dart';
import 'package:mobile/features/leaderboards/widgets/friends_league_board.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/current_month_fixtures_harness.dart';

GroupDto _group(String system) => GroupDto(
  id: 'g-1',
  name: 'Office',
  ownerId: 'u-1',
  inviteCode: 'ABCD23EFGH',
  createdAt: '2026-12-10T08:00:00.000Z',
  memberCount: 8,
  system: system,
);

Future<http.Response> _noLeague(http.Request request) async {
  switch (request.url.path) {
    case '/me/groups':
      return okJsonObject(MyGroupsDto(groups: <MyGroupEntryDto>[]).toJson());
    case '/me/fixture-predictions':
      return okJsonList(const []);
  }
  return http.Response('not found', 404);
}

Future<void> _pump(WidgetTester tester, {double textScale = 1}) async {
  final harness = buildCurrentMonthFixturesHarness(_noLeague);
  addTearDown(harness.dispose);
  tester.view.physicalSize = const Size(360, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      retry: (retryCount, error) => null,
      child: MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        locale: const Locale('ar'),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        theme: AppTheme.dark,
        home: const Scaffold(
          body: FriendsLeagueBoard(seasonId: 's-1', keyPrefix: 'friends'),
        ),
      ),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

void main() {
  test('the invitation names what each system competes on', () {
    expect(
      leagueShareText(_group('monthly')),
      startsWith('انضم إلى شلة «Office» في نُخبة، ونتنافس على ترتيب الشهر.\n'),
    );
    expect(
      leagueShareText(_group('weekly')),
      startsWith(
        'انضم إلى شلة «Office» في نُخبة، ونتنافس على ترتيب الأسبوع.\n',
      ),
    );
    expect(
      leagueShareText(_group('daily')),
      startsWith('انضم إلى شلة «Office» في نُخبة، ونتنافس على ترتيب اليوم.\n'),
    );
    expect(
      leagueShareText(_group('duels')),
      startsWith(
        'انضم إلى شلة «Office» في نُخبة، ونتنافس في مواجهة يومية: '
        'كل يوم تلاقي عضواً، والأكثر نقاطاً يفوز.\n',
      ),
    );
  });

  test('a system the app does not know gets the plain ranking', () {
    expect(
      leagueShareText(_group('quarterly')),
      startsWith('انضم إلى شلة «Office» في نُخبة، ونتنافس على الترتيب.\n'),
    );
  });

  test('every invitation keeps the link and the code', () {
    for (final String system in <String>[
      'monthly',
      'weekly',
      'daily',
      'duels',
    ]) {
      final String text = leagueShareText(_group(system));

      expect(text, contains('\n${leagueLinkFor('ABCD23EFGH')}\n'));
      expect(text, endsWith('أو أدخل الرمز: ABCD23EFGH'));
    }
  });

  testWidgets('a player with no league sees the WhatsApp card', (tester) async {
    await _pump(tester);

    expect(find.byKey(const Key('friends.start.whatsapp')), findsOneWidget);
    expect(find.text('عندكم توقعات في الواتساب؟'), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const Key('friends.start.whatsapp.create')),
    );
    await tester.tap(find.byKey(const Key('friends.start.whatsapp.create')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(CreateGroupScreen), findsOneWidget);
  });

  testWidgets('the card holds at 360px and text x2', (tester) async {
    await _pump(tester, textScale: 2);

    await tester.ensureVisible(
      find.byKey(const Key('friends.start.whatsapp.create')),
    );
    expect(
      find.byKey(const Key('friends.start.whatsapp.create')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
