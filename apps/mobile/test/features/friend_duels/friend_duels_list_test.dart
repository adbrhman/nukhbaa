/// The rooms of a league inside the friends' tab, through the real entry,
/// sheet and list, the real `FriendDuelsApi` and a fake server: the entry
/// counts the rooms and opens them, stays away while the switch is off, and
/// the rows hold at a narrow screen with large text.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/friend_duels/friend_duels_list.dart';
import 'package:mobile/features/leaderboards/widgets/friends_league_board.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/current_month_fixtures_harness.dart';
import '../../support/leaderboards_harness.dart' show errorEnvelope;

// NKfdl25
const GroupDto _league = GroupDto(
  id: 'g-1',
  name: 'Office',
  ownerId: 'u-1',
  inviteCode: 'ABCD23EFGH',
  createdAt: '2026-10-01T00:00:00.000Z',
  memberCount: 4,
);

const FriendDuelDto _gathering = FriendDuelDto(
  id: 'd-1',
  groupId: 'g-1',
  name: 'غرفة الأصدقاء',
  size: 10,
  status: 'gathering',
  memberCount: 7,
  creatorId: 'u-1',
  creatorName: 'سامي',
  createdAt: '2026-12-12T10:00:00.000Z',
  isMember: true,
);

const FriendDuelDto _finished = FriendDuelDto(
  id: 'd-2',
  groupId: 'g-1',
  name: 'الأبطال',
  size: 10,
  status: 'finished',
  memberCount: 10,
  creatorId: 'u-2',
  creatorName: 'نورة',
  createdAt: '2026-12-01T10:00:00.000Z',
  championUserId: 'u-3',
  championName: 'ريم',
);

const FriendDuelDto _suspended = FriendDuelDto(
  id: 'd-3',
  groupId: 'g-1',
  name: 'غرفة المكتب',
  size: 12,
  status: 'running',
  memberCount: 12,
  creatorId: 'u-4',
  creatorName: 'خالد',
  createdAt: '2026-12-05T10:00:00.000Z',
  suspended: true,
);

final class _Server {
  _Server({this.duels = const <FriendDuelDto>[], this.paused = false});

  final List<FriendDuelDto> duels;
  final bool paused;
  final List<String> paths = <String>[];

  int get roomReads =>
      paths.where((String p) => p == '/groups/g-1/duels').length;

  Future<http.Response> handle(http.Request request) async {
    paths.add(request.url.path);
    switch (request.url.path) {
      case '/groups/g-1/duels':
        if (paused) {
          return errorEnvelope(409, 'friend_duels.paused', 'Paused');
        }
        return okJsonObject(FriendDuelListDto(duels: duels).toJson());
      case '/me/groups':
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
      case '/groups/g-1/seasons/s-1/month-board':
        return okJsonObject(
          const FixtureLeaderboardDto(
            seasonId: 's-1',
            entries: <FixtureLeaderboardEntryDto>[
              FixtureLeaderboardEntryDto(
                rank: 1,
                participantId: 'p-friend',
                displayName: 'Friend',
                totalPoints: 9,
                fixturesScored: 4,
              ),
            ],
          ).toJson(),
        );
      case '/me/fixture-predictions':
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
  Widget body, {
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
        theme: AppTheme.dark,
        home: Scaffold(body: body),
      ),
    ),
  );
  await _settle(tester);
}

/// NKfrc01: the rooms are a tab of the league, not an entry opening a
/// sheet; the tab is pumped with the league card it sits in, so a create
/// button is there to press.
const Widget _entry = Scaffold(
  body: FriendDuelsList(groupId: 'g-1', keyPrefix: 'friends', onCreate: null),
);

void main() {
  test('the count of rooms in words', () {
    expect(friendDuelsCountLabel(0), 'لا غرف');
    expect(friendDuelsCountLabel(1), 'غرفة واحدة');
    expect(friendDuelsCountLabel(2), 'غرفتان');
    expect(friendDuelsCountLabel(3), '3 غرف');
    expect(friendDuelsCountLabel(10), '10 غرف');
    expect(friendDuelsCountLabel(11), '11 غرفة');
  });

  testWidgets('the list names the section and its rooms, newest first', (
    tester,
  ) async {
    final _Server server = _Server(
      duels: <FriendDuelDto>[_gathering, _finished],
    );
    await _pump(tester, server, _entry);

    // NKfrc01: the section's name and the line under it.
    expect(find.text('تحدّي الغرف'), findsOneWidget);
    expect(
      find.text(
        'منافسة داخل غرفة من أعضاء شلتك: فردية (من 10 إلى 20 لاعباً) أو فرق '
        'النخبة (كل فريق من 6 إلى 30). تبدأ بعد اكتمالها وموافقة إدارة '
        'التطبيق.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('friends.duels.room.d-1')), findsOneWidget);
    expect(find.byKey(const Key('friends.duels.room.d-2')), findsOneWidget);
    expect(
      find.text('بانتظار اكتمال العدد · 7 من 10 · أنشأها سامي · أنت فيها'),
      findsOneWidget,
    );
    expect(find.text('منتهية · أنشأها نورة'), findsOneWidget);
    expect(find.text('بطل الأبطال: ريم'), findsOneWidget);
    // The list was read once, on the way in.
    expect(server.roomReads, 1);
  });

  testWidgets('a suspended room says so whatever its status', (tester) async {
    final _Server server = _Server(duels: <FriendDuelDto>[_suspended]);
    await _pump(tester, server, _entry);

    expect(find.text('معلّقة · أنشأها خالد'), findsOneWidget);
    // NKfrc01: no sheet any more; the rooms are a tab.
  });

  testWidgets('a tapped room is handed over', (tester) async {
    FriendDuelDto? opened;
    final _Server server = _Server(duels: <FriendDuelDto>[_gathering]);
    await _pump(
      tester,
      server,
      Scaffold(
        body: FriendDuelsList(
          groupId: 'g-1',
          keyPrefix: 'friends',
          onOpen: (duel) => opened = duel,
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('friends.duels.room.d-1')));
    await _settle(tester);

    expect(opened, _gathering);
  });

  testWidgets('a room with no handler has no tap', (tester) async {
    final _Server server = _Server(duels: <FriendDuelDto>[_gathering]);
    await _pump(tester, server, _entry);

    await tester.tap(find.byKey(const Key('friends.duels.room.d-1')));
    await _settle(tester);

    expect(find.byKey(const Key('friends.duels.room.d-1')), findsOneWidget);
    expect(find.byKey(const Key('friends.duels.create')), findsNothing);
  });

  testWidgets('the create button shows with a handler', (tester) async {
    var created = 0;
    final _Server server = _Server(duels: <FriendDuelDto>[_gathering]);
    await _pump(
      tester,
      server,
      Scaffold(
        body: FriendDuelsList(
          groupId: 'g-1',
          keyPrefix: 'friends',
          onCreate: () => created++,
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('friends.duels.create')));
    await _settle(tester);

    expect(created, 1);
  });

  testWidgets('a league with no room says so', (tester) async {
    final _Server server = _Server();
    await _pump(tester, server, _entry);

    expect(find.byKey(const Key('friends.duels.empty')), findsOneWidget);
    expect(
      find.text('لا توجد غرف بعد. أنشئ الأولى وادعُ أعضاء شلتك للانضمام.'),
      findsOneWidget,
    );
  });

  testWidgets('nothing of the rooms is drawn while the switch is off', (
    tester,
  ) async {
    final _Server server = _Server(paused: true);
    await _pump(
      tester,
      server,
      const FriendsLeagueBoard(seasonId: 's-1', keyPrefix: 'friends'),
    );

    expect(find.text('تحدّي الغرف'), findsNothing);
    expect(find.byKey(const Key('friends.view.1')), findsNothing);
    expect(server.roomReads, 1);
  });

  testWidgets('a refused list says why and a retry reads it again', (
    tester,
  ) async {
    final _Server server = _Server(paused: true);
    await _pump(
      tester,
      server,
      const FriendDuelsList(groupId: 'g-1', keyPrefix: 'friends'),
    );

    expect(
      tester.widget<Text>(find.byKey(const Key('friends.duels.error'))).data,
      'تحدّي الغرف متوقف حاليًا.',
    );
    expect(server.roomReads, 1);

    await tester.tap(find.byKey(const Key('friends.duels.retry')));
    await _settle(tester);

    expect(server.roomReads, 2);
  });

  testWidgets('pulling the list reads the rooms again', (tester) async {
    final _Server server = _Server(duels: <FriendDuelDto>[_gathering]);
    await _pump(
      tester,
      server,
      const FriendDuelsList(groupId: 'g-1', keyPrefix: 'friends'),
    );
    expect(server.roomReads, 1);

    await tester.fling(
      find.byKey(const Key('friends.duels.list')),
      const Offset(0, 400),
      1000,
    );
    await _settle(tester);

    expect(server.roomReads, 2);
    expect(find.byKey(const Key('friends.duels.room.d-1')), findsOneWidget);
  });

  testWidgets('rows hold at 360px and text x2, to the last one', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const String long = 'غرفة أصدقاء المكتب القديم وجيران الحي وزملاء الدراسة';
    final _Server server = _Server(
      duels: <FriendDuelDto>[
        for (final FriendDuelDto d in <FriendDuelDto>[
          _gathering,
          _finished,
          _suspended,
        ])
          FriendDuelDto(
            id: d.id,
            groupId: d.groupId,
            name: long,
            size: d.size,
            status: d.status,
            memberCount: d.memberCount,
            creatorId: d.creatorId,
            creatorName: 'صاحب الغرفة صاحب الاسم الطويل جداً',
            createdAt: d.createdAt,
            suspended: d.suspended,
            isMember: d.isMember,
            championUserId: d.championUserId,
            championName: d.championName,
          ),
      ],
    );
    await _pump(
      tester,
      server,
      const FriendDuelsList(groupId: 'g-1', keyPrefix: 'friends'),
      textScale: 2,
    );

    await tester.scrollUntilVisible(
      find.byKey(const Key('friends.duels.room.d-3')),
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('friends.duels.list')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.byKey(const Key('friends.duels.room.d-3')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the friends board holds the rooms as its last tab', (
    tester,
  ) async {
    final _Server server = _Server(duels: <FriendDuelDto>[_gathering]);
    await _pump(
      tester,
      server,
      const FriendsLeagueBoard(seasonId: 's-1', keyPrefix: 'friends'),
    );

    expect(find.byKey(const Key('friends.view.1')), findsOneWidget);
    expect(find.text('تحدّي الغرف'), findsOneWidget);
    expect(find.byKey(const Key('friends.item.p-friend')), findsOneWidget);

    await tester.tap(find.byKey(const Key('friends.view.1')));
    await _settle(tester);

    expect(find.byKey(const Key('friends.duels.room.d-1')), findsOneWidget);
  });

  testWidgets('with the switch off the friends board is as it was', (
    tester,
  ) async {
    final _Server server = _Server(paused: true);
    await _pump(
      tester,
      server,
      const FriendsLeagueBoard(seasonId: 's-1', keyPrefix: 'friends'),
    );

    expect(find.text('تحدّي الغرف'), findsNothing);
    expect(find.byKey(const Key('friends.item.p-friend')), findsOneWidget);
    expect(find.byKey(const Key('friends.invite')), findsOneWidget);
  });
}
