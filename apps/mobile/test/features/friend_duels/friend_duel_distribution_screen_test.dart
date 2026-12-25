/// The distribution page, opened from the room's page, over the real
/// `FriendDuelsApi` and a fake server.
library;

import 'dart:convert';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/auth/session_controller.dart';
import 'package:mobile/features/auth/session_state.dart';
import 'package:mobile/features/friend_duels/friend_duel_screen.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/current_month_fixtures_harness.dart';

// NKtlg10g
const String _base = '/groups/g-1/duels/d-1';

/// Two teams of six led by `u-1` (who owns the room) and `u-7`; the second
/// has [second] players.
FriendDuelSheetDto _room(int second) => FriendDuelSheetDto(
  duel: FriendDuelDto(
    id: 'd-1',
    groupId: 'g-1',
    name: 'غرفة الفرق',
    size: 12,
    status: 'gathering',
    memberCount: 6 + second,
    creatorId: 'u-1',
    creatorName: 'سامي',
    createdAt: '2026-12-01T10:00:00.000Z',
    mode: FriendDuelDto.modeTeams,
    teamSize: 6,
    isMember: true,
  ),
  members: <FriendDuelMemberDto>[
    for (var i = 1; i <= 6 + second; i++)
      FriendDuelMemberDto(
        userId: 'u-$i',
        displayName: 'لاعب $i',
        isCreator: i == 1,
        teamId: i <= 6 ? 't-1' : 't-2',
      ),
  ],
  teams: const <FriendDuelTeamDto>[
    FriendDuelTeamDto(id: 't-1', name: 'الصقور', leaderId: 'u-1'),
    FriendDuelTeamDto(id: 't-2', name: 'النسور', leaderId: 'u-7'),
  ],
);

// NKfrd01
/// A room where only the organizer's team is open.
FriendDuelSheetDto _solo() => FriendDuelSheetDto(
  duel: _room(0).duel,
  members: const <FriendDuelMemberDto>[
    FriendDuelMemberDto(
      userId: 'u-1',
      displayName: 'لاعب 1',
      isCreator: true,
      teamId: 't-1',
    ),
  ],
  teams: const <FriendDuelTeamDto>[
    FriendDuelTeamDto(id: 't-1', name: 'الصقور', leaderId: 'u-1'),
  ],
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Finder _key(String key) => find.byKey(Key(key));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(_key(key));
  await _settle(tester);
}

/// Opens the room's page as [me] and returns the commands the app sent.
Future<List<http.Request>> _open(
  WidgetTester tester, {
  String me = 'u-1',
  int second = 6,
  bool solo = false,
  double textScale = 1,
  Size size = const Size(400, 2400),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final List<http.Request> sent = <http.Request>[];
  final harness = buildCurrentMonthFixturesHarness((request) async {
    if (request.method != 'GET') {
      sent.add(request);
      return okJsonObject(<String, Object?>{
        'moved': true,
        'distributed': true,
        'started': true,
      });
    }
    return switch (request.url.path) {
      _base => okJsonObject((solo ? _solo() : _room(second)).toJson()),
      '$_base/balance' => okJsonObject(<String, Object?>{
        'balance': const FriendDuelBalanceDto(
          percent: 62,
          unbalanced: true,
          weakestTeamId: 't-2',
          strongestTeamId: 't-1',
        ).toJson(),
      }),
      _ => http.Response('not found', 404),
    };
  });
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...harness.overrides,
        sessionControllerProvider.overrideWithBuild(
          (ref, notifier) => SessionAuthenticated(
            AuthenticatedUserDto(userId: me, role: 'user', status: 'active'),
          ),
        ),
      ],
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
        home: const FriendDuelScreen(groupId: 'g-1', duelId: 'd-1'),
      ),
    ),
  );
  await _settle(tester);
  return sent;
}

void main() {
  testWidgets('only the organizer is offered the distribution', (tester) async {
    await _open(tester, me: 'u-7');
    expect(_key('duel.team.distribute'), findsNothing);
  });

  testWidgets('two taps swap players of two teams', (tester) async {
    final sent = await _open(tester);
    await _tap(tester, 'duel.team.distribute');
    await _tap(tester, 'duel.dist.player.u-2');
    await _tap(tester, 'duel.dist.player.u-8');
    expect(sent.single.method, 'PUT');
    expect(sent.single.url.path, '$_base/teams/t-2/members/u-2');
    expect(jsonDecode(sent.single.body), <String, Object?>{'swap_with': 'u-8'});
  });

  testWidgets('dragging a player onto another swaps them', (tester) async {
    final sent = await _open(tester);
    await _tap(tester, 'duel.team.distribute');
    final TestGesture drag = await tester.startGesture(
      tester.getCenter(_key('duel.dist.player.u-2')),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await drag.moveTo(tester.getCenter(_key('duel.dist.player.u-8')));
    await tester.pump();
    await drag.up();
    await _settle(tester);
    expect(sent.single.url.path, '$_base/teams/t-2/members/u-2');
    expect(jsonDecode(sent.single.body), <String, Object?>{'swap_with': 'u-8'});
  });

  testWidgets('a team with a free place takes a player', (tester) async {
    final sent = await _open(tester, second: 5);
    await _tap(tester, 'duel.team.distribute');
    final FilledButton start = tester.widget(_key('duel.dist.start'));
    expect(start.onPressed, isNull);
    await _tap(tester, 'duel.dist.player.u-2');
    await _tap(tester, 'duel.dist.head.t-2');
    expect(sent.single.url.path, '$_base/teams/t-2/members/u-2');
    expect(jsonDecode(sent.single.body), <String, Object?>{});
  });

  testWidgets('the automatic distribution is the server one', (tester) async {
    final sent = await _open(tester);
    await _tap(tester, 'duel.team.distribute');
    await _tap(tester, 'duel.dist.auto');
    expect(sent.single.url.path, '$_base/distribute');
  });

  testWidgets('one open team cannot be distributed, and says so', (
    tester,
  ) async {
    final sent = await _open(tester, solo: true);
    await _tap(tester, 'duel.team.distribute');
    final OutlinedButton auto = tester.widget(_key('duel.dist.auto'));
    expect(auto.onPressed, isNull);
    expect(_key('duel.dist.auto.note'), findsOneWidget);
    await _tap(tester, 'duel.dist.auto');
    expect(sent, isEmpty);
  });

  testWidgets('two open teams show no note and can be distributed', (
    tester,
  ) async {
    await _open(tester);
    await _tap(tester, 'duel.team.distribute');
    expect(_key('duel.dist.auto.note'), findsNothing);
  });

  testWidgets('an unbalanced start needs a yes, then goes back', (
    tester,
  ) async {
    final sent = await _open(tester);
    await _tap(tester, 'duel.team.distribute');
    expect(_key('duel.balance.warning'), findsOneWidget);
    expect(
      tester.widget<Text>(_key('duel.balance')).data,
      endsWith(': \u200E62%'),
    );
    await _tap(tester, 'duel.dist.start');
    await _tap(tester, 'duel.confirm.back');
    expect(sent, isEmpty);
    await _tap(tester, 'duel.dist.start');
    await _tap(tester, 'duel.confirm.ok');
    expect(sent.single.url.path, '$_base/start');
    expect(jsonDecode(sent.single.body), <String, Object?>{'confirmed': true});
    expect(_key('duel.dist.start'), findsNothing);
  });

  testWidgets('the page holds at 360px with text x2', (tester) async {
    await _open(tester, textScale: 2, size: const Size(360, 5000));
    await _tap(tester, 'duel.team.distribute');
    expect(_key('duel.dist.start'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
