/// The duels day of a `duels` group through the real board, the real
/// `GroupsApi` and a fake server (sqd08e): the day's duels are drawn as the
/// server settled them, a day not written yet says so in words, the bar
/// walks between days, and a cancelled day is a line of its own.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart' as intl;
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/leaderboards/widgets/group_duel_day_board.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/current_month_fixtures_harness.dart';

final class _Server {
  /// The days the server has written, by key. Absent: `null` (not written).
  final Map<String, Map<String, Object?>> days = <String, Map<String, Object?>>{
    '2026-12-10': GroupDuelDayDto(
      cycleNo: 2,
      rosterSize: 4,
      day: '2026-12-10',
      status: GroupDuelDayDto.statusSettled,
      dayNo: 3,
      resting: 'u-3',
      restingName: 'Third',
      duels: <GroupDuelDayPairDto>[
        GroupDuelDayPairDto(
          first: 'u-1',
          firstName: 'Me',
          firstPoints: 9,
          second: 'u-2',
          secondName: 'Friend',
          secondPoints: 4,
          result: GroupDuelDayPairDto.resultFirstWins,
        ),
      ],
    ).toJson(),
    '2026-12-11': GroupDuelDayDto(
      cycleNo: 2,
      rosterSize: 4,
      day: '2026-12-11',
      status: GroupDuelDayDto.statusCancelled,
      duels: const <GroupDuelDayPairDto>[],
    ).toJson(),
  };

  final List<String> paths = <String>[];

  Future<http.Response> handle(http.Request request) async {
    final String path = request.url.path;
    paths.add(path);
    if (path.startsWith('/groups/g-1/duels-day/')) {
      final String key = path.split('/').last;
      final Map<String, Object?>? day = days[key];
      return day == null
          ? http.Response(
              'null',
              200,
              headers: const {'content-type': 'application/json'},
            )
          : okJsonObject(day);
    }
    return http.Response('not found', 404);
  }
}

/// The parent of the board: it keeps the day, as the league tab does, so the
/// bar's buttons walk the board.
class _Host extends StatefulWidget {
  const _Host({required this.initial});

  final DateTime initial;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late DateTime _day = widget.initial;

  @override
  Widget build(BuildContext context) {
    return GroupDuelDayBoard(
      groupId: 'g-1',
      day: _day,
      firstDay: DateTime(2026, 12, 8),
      lastDay: DateTime(2026, 12, 12),
      keyPrefix: 'duels',
      onSelected: (DateTime picked) => setState(() => _day = picked),
    );
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _pump(
  WidgetTester tester,
  _Server server, {
  required DateTime day,
  Size size = const Size(1080, 2400),
  double textScale = 1,
}) async {
  final harness = buildCurrentMonthFixturesHarness(server.handle);
  addTearDown(harness.dispose);
  tester.view.physicalSize = size;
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
        home: Scaffold(body: _Host(initial: day)),
      ),
    ),
  );
  await _settle(tester);
}

void main() {
  testWidgets('a written day shows its duels as the server settled them', (
    tester,
  ) async {
    final _Server server = _Server();
    await _pump(tester, server, day: DateTime(2026, 12, 10));

    expect(server.paths, contains('/groups/g-1/duels-day/2026-12-10'));
    expect(find.text('Me'), findsOneWidget);
    expect(find.text('Friend'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('duels.duel.u-1.points'))).data,
      '9 - 4',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('duels.duel.u-1.result'))).data,
      'فاز Me',
    );
    // Cards are parted by space, not by a line (scr19).
    expect(find.byType(Divider), findsNothing);
  });

  testWidgets('a day not written yet says so in words', (tester) async {
    final _Server server = _Server();
    await _pump(tester, server, day: DateTime(2026, 12, 9));

    expect(server.paths, contains('/groups/g-1/duels-day/2026-12-09'));
    expect(find.byKey(const Key('duels.empty')), findsOneWidget);
    expect(find.text('لا مواجهات في هذا اليوم بعد.'), findsOneWidget);
    expect(find.byKey(const Key('browse.error')), findsNothing);
  });

  testWidgets('a cancelled day is a line of its own', (tester) async {
    final _Server server = _Server();
    await _pump(tester, server, day: DateTime(2026, 12, 11));

    expect(find.byKey(const Key('duels.cancelled')), findsOneWidget);
    expect(find.text('أُلغي هذا اليوم: لم تُحسم مبارياته.'), findsOneWidget);
    expect(find.byKey(const Key('duels.list')), findsNothing);
  });

  testWidgets('the bar walks to the day before', (tester) async {
    final _Server server = _Server();
    await _pump(tester, server, day: DateTime(2026, 12, 10));

    await tester.tap(find.byKey(const Key('duels.day.previous')));
    await _settle(tester);

    expect(server.paths, contains('/groups/g-1/duels-day/2026-12-09'));
  });

  testWidgets('the day holds at 360px and text x2', (tester) async {
    await _pump(
      tester,
      _Server(),
      day: DateTime(2026, 12, 10),
      size: const Size(360, 1200),
      textScale: 2,
    );

    expect(find.byKey(const Key('duels.duel.u-1.name')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the day bar shows the day the server names', (tester) async {
    await _pump(tester, _Server(), day: DateTime(2026, 12, 10));

    final String label = intl.DateFormat(
      'EEEE d MMMM yyyy',
      'ar',
    ).format(DateTime(2026, 12, 10));
    expect(find.text(label), findsOneWidget);
  });
}
