/// The room form through the real screen, the real `FriendDuelsApi` and a
/// fake server: what it sends, what it hands back, how a refusal reads, that
/// it holds at a narrow screen with large text, and that the friends' board
/// opens it from the rooms sheet.
library;

import 'dart:convert';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/friend_duels/create_friend_duel_screen.dart';
import 'package:mobile/features/leaderboards/widgets/friends_league_board.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/current_month_fixtures_harness.dart';
import '../../support/leaderboards_harness.dart' show errorEnvelope;

// NKfdl26
const GroupDto _league = GroupDto(
  id: 'g-1',
  name: 'Office',
  ownerId: 'u-1',
  inviteCode: 'ABCD23EFGH',
  createdAt: '2026-10-01T00:00:00.000Z',
  memberCount: 4,
);

const FriendDuelDto _created = FriendDuelDto(
  id: 'd-9',
  groupId: 'g-1',
  name: 'غرفة المكتب',
  size: 12,
  status: 'gathering',
  memberCount: 1,
  creatorId: 'u-1',
  creatorName: 'سامي',
  createdAt: '2026-12-13T10:00:00.000Z',
  isMember: true,
);

// NKtmd11a room
/// What the server answers for a team room: nobody seated yet.
const FriendDuelDto _createdTeams = FriendDuelDto(
  id: 'd-10',
  groupId: 'g-1',
  name: 'بطولة الحارة',
  size: 32,
  status: 'gathering',
  memberCount: 0,
  creatorId: 'u-1',
  creatorName: 'سامي',
  createdAt: '2026-12-13T10:00:00.000Z',
  mode: FriendDuelDto.modeTeams,
  teamSize: 8,
);

final class _Server {
  _Server({this.refuse});

  /// The error code the create route answers with, when set.
  final String? refuse;
  final List<Map<String, Object?>> bodies = <Map<String, Object?>>[];
  final List<String> paths = <String>[];

  Future<http.Response> handle(http.Request request) async {
    paths.add('${request.method} ${request.url.path}');
    switch ('${request.method} ${request.url.path}') {
      case 'POST /groups/g-1/duels':
        bodies.add(
          (jsonDecode(request.body) as Map<String, dynamic>)
              .cast<String, Object?>(),
        );
        if (refuse != null) return errorEnvelope(409, refuse!, 'Refused');
        // NKtmd11a answer
        return okJsonObject(
          (bodies.last['mode'] == 'teams' ? _createdTeams : _created).toJson(),
        );
      case 'GET /groups/g-1/duels':
        return okJsonObject(const FriendDuelListDto(duels: []).toJson());
      case 'GET /me/groups':
        return okJsonObject(
          const MyGroupsDto(
            groups: <MyGroupEntryDto>[
              MyGroupEntryDto(
                group: _league,
                role: 'owner',
                joinedAt: '2026-10-01T00:00:00.000Z',
              ),
            ],
          ).toJson(),
        );
      case 'GET /groups/g-1/seasons/s-1/month-board':
        return okJsonObject(
          const FixtureLeaderboardDto(
            seasonId: 's-1',
            entries: <FixtureLeaderboardEntryDto>[],
          ).toJson(),
        );
      case 'GET /me/fixture-predictions':
        return okJsonList(const <Object?>[]);
    }
    return http.Response('not found', 404);
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _pump(
  WidgetTester tester,
  _Server server,
  Widget home, {
  double textScale = 1,
}) async {
  final harness = buildCurrentMonthFixturesHarness(server.handle);
  addTearDown(harness.dispose);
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
        home: home,
      ),
    ),
  );
  await _settle(tester);
}

/// A page whose button opens the form and keeps what the form hands back.
final class _Opener extends StatelessWidget {
  const _Opener({required this.onResult});

  final void Function(FriendDuelDto? room) onResult;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: ElevatedButton(
        key: const Key('opener'),
        onPressed: () async {
          final FriendDuelDto? room = await Navigator.of(context)
              .push<FriendDuelDto>(
                MaterialPageRoute<FriendDuelDto>(
                  builder: (_) => const CreateFriendDuelScreen(groupId: 'g-1'),
                ),
              );
          onResult(room);
        },
        child: const Text('open'),
      ),
    ),
  );
}

Future<void> _openForm(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('opener')));
  await _settle(tester);
}

Future<void> _type(WidgetTester tester, String name) async {
  await tester.enterText(find.byKey(const Key('createDuel.nameField')), name);
  await tester.pump();
}

// NKtmd11a tap
/// Taps the widget keyed [key], scrolling it into view first: the team form
/// is taller than the test screen.
Future<void> _tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pump();
  await tester.tap(find.byKey(Key(key)));
  await tester.pump();
}

void main() {
  testWidgets('without a name the room cannot be made', (tester) async {
    final _Server server = _Server();
    await _pump(tester, server, _Opener(onResult: (_) {}));
    await _openForm(tester);

    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('createDuel.submit')))
          .onPressed,
      isNull,
    );

    await _type(tester, '   ');
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('createDuel.submit')))
          .onPressed,
      isNull,
    );

    await _type(tester, 'غرفة المكتب');
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('createDuel.submit')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('the chosen seats and the trimmed name are sent, the room back', (
    tester,
  ) async {
    FriendDuelDto? room;
    final _Server server = _Server();
    await _pump(tester, server, _Opener(onResult: (r) => room = r));
    await _openForm(tester);

    await _type(tester, '  غرفة المكتب  ');
    await tester.tap(find.byKey(const Key('createDuel.size.12')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('createDuel.submit')));
    await _settle(tester);

    expect(server.bodies, hasLength(1));
    expect(server.bodies.single['name'], 'غرفة المكتب');
    expect(server.bodies.single['size'], 12);
    expect(room, _created);
    expect(find.byKey(const Key('createDuel.title')), findsNothing);
  });

  testWidgets('ten seats are the start', (tester) async {
    final _Server server = _Server();
    await _pump(tester, server, _Opener(onResult: (_) {}));
    await _openForm(tester);

    await _type(tester, 'غرفة');
    await tester.tap(find.byKey(const Key('createDuel.submit')));
    await _settle(tester);

    expect(server.bodies.single['size'], 10);
  });

  testWidgets('a refusal is read in words and the form stays', (tester) async {
    FriendDuelDto? room;
    final _Server server = _Server(refuse: 'friend_duel.creator_has_open_room');
    await _pump(tester, server, _Opener(onResult: (r) => room = r));
    await _openForm(tester);

    await _type(tester, 'غرفة المكتب');
    await tester.tap(find.byKey(const Key('createDuel.submit')));
    await _settle(tester);

    expect(
      tester.widget<Text>(find.byKey(const Key('createDuel.error'))).data,
      'لديك غرفة لم تنتهِ بعد.',
    );
    expect(room, isNull);
    expect(find.byKey(const Key('createDuel.title')), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('createDuel.submit')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('a paused switch reads as paused', (tester) async {
    final _Server server = _Server(refuse: 'friend_duels.paused');
    await _pump(tester, server, _Opener(onResult: (_) {}));
    await _openForm(tester);

    await _type(tester, 'غرفة');
    await tester.tap(find.byKey(const Key('createDuel.submit')));
    await _settle(tester);

    expect(
      tester.widget<Text>(find.byKey(const Key('createDuel.error'))).data,
      'غرف التحدّي متوقفة حاليًا.',
    );
  });

  testWidgets('the form holds at 360px and text x2', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final _Server server = _Server();
    await _pump(tester, server, _Opener(onResult: (_) {}), textScale: 2);
    await _openForm(tester);

    await _type(tester, 'غرفة أصدقاء المكتب القديم وجيران الحي');
    await tester.ensureVisible(find.byKey(const Key('createDuel.size.20')));
    await tester.tap(find.byKey(const Key('createDuel.size.20')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('createDuel.submit')));
    await tester.tap(find.byKey(const Key('createDuel.submit')));
    await _settle(tester);

    expect(tester.takeException(), isNull);
    expect(server.bodies.single['size'], 20);
  });

  testWidgets('the friends board opens the form from the rooms sheet', (
    tester,
  ) async {
    final _Server server = _Server();
    await _pump(
      tester,
      server,
      const Scaffold(
        body: FriendsLeagueBoard(seasonId: 's-1', keyPrefix: 'friends'),
      ),
    );

    await tester.tap(find.byKey(const Key('friends.duels')));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('friends.duels.create')));
    await _settle(tester);

    expect(find.byType(CreateFriendDuelScreen), findsOneWidget);
    expect(find.byKey(const Key('createDuel.nameField')), findsOneWidget);
  });

  // NKtmd11a tests
  testWidgets('a room is of single players until the form says teams', (
    tester,
  ) async {
    final _Server server = _Server();
    await _pump(tester, server, _Opener(onResult: (_) {}));
    await _openForm(tester);

    expect(find.byKey(const Key('createDuel.mode.individual')), findsOneWidget);
    expect(find.byKey(const Key('createDuel.size.10')), findsOneWidget);
    expect(find.byKey(const Key('createDuel.teams.2')), findsNothing);
    expect(find.byKey(const Key('createDuel.teamSize.6')), findsNothing);
    expect(find.byKey(const Key('createDuel.total')), findsNothing);
    expect(find.textContaining('أنت أول لاعب فيها'), findsOneWidget);

    await _type(tester, 'غرفة');
    await _tapKey(tester, 'createDuel.submit');
    await _settle(tester);

    expect(server.bodies.single['mode'], 'individual');
    expect(server.bodies.single['team_size'], isNull);
    expect(server.bodies.single['size'], 10);
  });

  testWidgets('the teams choice swaps the seats for teams and their size', (
    tester,
  ) async {
    final _Server server = _Server();
    await _pump(tester, server, _Opener(onResult: (_) {}));
    await _openForm(tester);

    await _tapKey(tester, 'createDuel.mode.teams');

    expect(find.byKey(const Key('createDuel.size.10')), findsNothing);
    for (final int count in <int>[2, 4, 6, 8]) {
      expect(find.byKey(Key('createDuel.teams.$count')), findsOneWidget);
    }
    for (final int count in <int>[3, 5, 7]) {
      expect(find.byKey(Key('createDuel.teams.$count')), findsOneWidget);
    }
    for (var size = 6; size <= 30; size += 2) {
      expect(find.byKey(Key('createDuel.teamSize.$size')), findsOneWidget);
    }
    expect(find.byKey(const Key('createDuel.teamSize.4')), findsNothing);
    expect(find.byKey(const Key('createDuel.teamSize.32')), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const Key('createDuel.total'))).data,
      'عدد الفرق 2، وحجم الفريق 6، فالمجموع 12 لاعبًا.',
    );
    expect(find.textContaining('أنت أول لاعب فيها'), findsNothing);
    expect(find.textContaining('آخر فريق محجوز لك'), findsOneWidget);

    await _tapKey(tester, 'createDuel.mode.individual');

    expect(find.byKey(const Key('createDuel.size.10')), findsOneWidget);
    expect(find.byKey(const Key('createDuel.teams.2')), findsNothing);
    expect(find.textContaining('أنت أول لاعب فيها'), findsOneWidget);
  });

  testWidgets('a team room sends its mode, team size and the total seats', (
    tester,
  ) async {
    FriendDuelDto? room;
    final _Server server = _Server();
    await _pump(tester, server, _Opener(onResult: (r) => room = r));
    await _openForm(tester);

    await _type(tester, '  بطولة الحارة  ');
    await _tapKey(tester, 'createDuel.mode.teams');
    await _tapKey(tester, 'createDuel.teams.4');
    await _tapKey(tester, 'createDuel.teamSize.8');

    expect(
      tester.widget<Text>(find.byKey(const Key('createDuel.total'))).data,
      'عدد الفرق 4، وحجم الفريق 8، فالمجموع 32 لاعبًا.',
    );

    await _tapKey(tester, 'createDuel.submit');
    await _settle(tester);

    expect(server.bodies, hasLength(1));
    expect(server.bodies.single['name'], 'بطولة الحارة');
    expect(server.bodies.single['mode'], 'teams');
    expect(server.bodies.single['team_size'], 8);
    expect(server.bodies.single['size'], 32);
    expect(room, _createdTeams);
    expect(find.byKey(const Key('createDuel.title')), findsNothing);
  });

  // NKtlg09
  testWidgets('a team room takes an odd count and an odd size', (tester) async {
    final _Server server = _Server();
    await _pump(tester, server, _Opener(onResult: (_) {}));
    await _openForm(tester);

    await _type(tester, 'بطولة');
    await _tapKey(tester, 'createDuel.mode.teams');
    await _tapKey(tester, 'createDuel.teams.3');
    await _tapKey(tester, 'createDuel.teamSize.7');

    expect(
      tester.widget<Text>(find.byKey(const Key('createDuel.total'))).data,
      'عدد الفرق 3، وحجم الفريق 7، فالمجموع 21 لاعبًا.',
    );

    await _tapKey(tester, 'createDuel.submit');
    await _settle(tester);

    expect(server.bodies.single['mode'], 'teams');
    expect(server.bodies.single['team_size'], 7);
    expect(server.bodies.single['size'], 21);
  });

  testWidgets('a team room starts at two teams of six', (tester) async {
    final _Server server = _Server();
    await _pump(tester, server, _Opener(onResult: (_) {}));
    await _openForm(tester);

    await _type(tester, 'بطولة');
    await _tapKey(tester, 'createDuel.mode.teams');
    await _tapKey(tester, 'createDuel.submit');
    await _settle(tester);

    expect(server.bodies.single['mode'], 'teams');
    expect(server.bodies.single['team_size'], 6);
    expect(server.bodies.single['size'], 12);
  });

  for (final MapEntry<String, String> refusal in <String, String>{
    'friend_duel.invalid_team_size': 'حجم الفريق من 6 إلى 30.',
    'friend_duel.invalid_team_count': 'عدد الفرق من 2 إلى 8.',
  }.entries) {
    testWidgets('a refused team shape (${refusal.key}) reads in words', (
      tester,
    ) async {
      FriendDuelDto? room;
      final _Server server = _Server(refuse: refusal.key);
      await _pump(tester, server, _Opener(onResult: (r) => room = r));
      await _openForm(tester);

      await _type(tester, 'بطولة');
      await _tapKey(tester, 'createDuel.mode.teams');
      await _tapKey(tester, 'createDuel.submit');
      await _settle(tester);

      expect(
        tester.widget<Text>(find.byKey(const Key('createDuel.error'))).data,
        refusal.value,
      );
      expect(room, isNull);
      expect(find.byKey(const Key('createDuel.title')), findsOneWidget);
      expect(
        tester
            .widget<ChoiceChip>(find.byKey(const Key('createDuel.mode.teams')))
            .selected,
        isTrue,
      );
    });
  }

  testWidgets('the team form holds at 360px and text x2', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final _Server server = _Server();
    await _pump(tester, server, _Opener(onResult: (_) {}), textScale: 2);
    await _openForm(tester);

    await _type(tester, 'بطولة أصدقاء المكتب القديم وجيران الحي');
    await _tapKey(tester, 'createDuel.mode.teams');
    await _tapKey(tester, 'createDuel.teams.8');
    await _tapKey(tester, 'createDuel.teamSize.30');
    await _tapKey(tester, 'createDuel.submit');
    await _settle(tester);

    expect(tester.takeException(), isNull);
    expect(server.bodies.single['size'], 240);
    expect(server.bodies.single['team_size'], 30);
  });
}
