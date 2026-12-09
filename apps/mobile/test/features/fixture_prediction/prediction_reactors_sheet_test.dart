/// Who reacted to my own prediction (migration 0094, rxr01c), through the
/// real board, the real `PredictionApi` and a fake server: my cell's sheet
/// lists the players who reacted, newest first, with what each gave and
/// when; a player this phone blocked shows as blocked; another player's
/// sheet, an empty answer and a refused one show no list; and a long list
/// scrolls to its last row at 360px and text x2.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/format/timestamps.dart';
import 'package:mobile/features/fixture_prediction/widgets/fixture_predictions_board_page.dart';
import 'package:mobile/features/moderation/blocked_players.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/current_month_fixtures_harness.dart';

const String _myReactorsPath = '/seasons/s-1/fixtures/f-1/my-reactors';

String _minutesAgo(int minutes) => DateTime.now()
    .toUtc()
    .subtract(Duration(minutes: minutes))
    .toIso8601String();

Map<String, Object?> _prediction(String participantId, String name) =>
    FixturePredictionDto(
      id: 'pr-$participantId',
      participantId: participantId,
      fixtureId: 'f-1',
      submittedAt: '2026-10-06T12:00:00.000Z',
      homeGoals: 2,
      awayGoals: 1,
      isDouble: false,
      displayName: name,
    ).toJson();

PredictionReactorDto _reactor(
  String id,
  String name,
  String kind,
  DateTime at,
) => PredictionReactorDto(
  participantId: id,
  displayName: name,
  kind: kind,
  reactedAt: at,
);

/// A started match with two predictions, mine and khaled's; [reactors] is
/// what `my-reactors` answers, or [reactorsStatus] when it is not 200.
final class _Server {
  _Server({
    required this.kickoffAt,
    required this.reactors,
    required this.reactorsStatus,
  });

  final String kickoffAt;
  final List<PredictionReactorDto> reactors;
  final int reactorsStatus;
  final List<http.Request> requests = <http.Request>[];

  Future<http.Response> handle(http.Request request) async {
    requests.add(request);
    switch (request.url.path) {
      case _myReactorsPath:
        if (reactorsStatus != 200) {
          return http.Response('not found', reactorsStatus);
        }
        return okJsonObject(PredictionReactorsDto(reactors: reactors).toJson());
      case '/feed/current-month-fixtures':
        return okJsonList([
          CurrentMonthFixtureItemDto(
            competitionId: 'c-1',
            competitionName: 'League',
            seasonLabel: '10/2026',
            fixture: SeasonFixtureCardDto(
              seasonId: 's-1',
              fixtureId: 'f-1',
              homeTeam: 'Arsenal',
              awayTeam: 'Chelsea',
              kickoffAt: kickoffAt,
            ),
          ).toJson(),
        ]);
      case '/me/fixture-predictions':
        return okJsonList([_prediction('p-me', 'Ahmad')]);
      case '/seasons/s-1/fixtures/f-1/predictions':
        return okJsonList([
          _prediction('p-me', 'Ahmad'),
          _prediction('p-khaled', 'Khaled'),
        ]);
      case '/seasons/s-1/fixtures/f-1/scores':
        return okJsonObject(
          const FixtureScoresDto(
            fixtureId: 'f-1',
            scores: <ParticipantFixtureScoreDto>[],
          ).toJson(),
        );
      case '/seasons/s-1/fixtures/f-1/reactions':
        return okJsonObject(
          const PredictionReactionsDto(
            reactions: <PredictionReactionTallyDto>[
              PredictionReactionTallyDto(
                participantId: 'p-me',
                counts: <String, int>{'fire': 2},
              ),
            ],
          ).toJson(),
        );
      case '/teams':
        return okJsonList(const []);
    }
    return http.Response('not found', 404);
  }

  int count(String path) => requests.where((r) => r.url.path == path).length;
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<_Server> _pump(
  WidgetTester tester, {
  List<PredictionReactorDto> reactors = const <PredictionReactorDto>[],
  int reactorsStatus = 200,
  Map<String, String> blocked = const <String, String>{},
  double textScale = 1,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
  final _Server server = _Server(
    kickoffAt: _minutesAgo(10),
    reactors: reactors,
    reactorsStatus: reactorsStatus,
  );
  final harness = buildCurrentMonthFixturesHarness(server.handle);
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...harness.overrides,
        blockedPlayersStoreProvider.overrideWithValue(
          InMemoryBlockedPlayersStore(blocked),
        ),
      ],
      retry: (retryCount, error) => null,
      child: MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        locale: const Locale('ar'),
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: FixturePredictionsBoardPage(kickoffAt: _minutesAgo(10)),
      ),
    ),
  );
  await _frames(tester);
  return server;
}

Future<void> _openCell(WidgetTester tester, String participantId) async {
  await tester.tap(
    find.byKey(Key('fixturePredictions.cell.f-1.$participantId')),
  );
  await _frames(tester);
  expect(find.byKey(const Key('reactionSheet')), findsOneWidget);
}

void main() {
  testWidgets('my sheet lists who reacted, newest first', (tester) async {
    final _Server server = await _pump(
      tester,
      reactors: [
        _reactor('p-sara', 'Sara', 'clap', DateTime.utc(2026, 10, 6, 19, 30)),
        _reactor('p-omar', 'Omar', 'fire', DateTime.utc(2026, 10, 6, 19)),
      ],
    );

    await _openCell(tester, 'p-me');

    expect(server.count(_myReactorsPath), 1);
    final Finder sara = find.byKey(const Key('reactionSheet.reactor.p-sara'));
    final Finder omar = find.byKey(const Key('reactionSheet.reactor.p-omar'));
    expect(sara, findsOneWidget);
    expect(omar, findsOneWidget);
    expect(tester.getTopLeft(sara).dy, lessThan(tester.getTopLeft(omar).dy));
    expect(
      find.descendant(of: sara, matching: find.text('Sara')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: omar,
        matching: find.byIcon(Icons.local_fire_department_rounded),
      ),
      findsOneWidget,
    );
    final BuildContext context = tester.element(
      find.byKey(const Key('reactionSheet.reactors')),
    );
    expect(
      find.descendant(
        of: sara,
        matching: find.text(
          formatDayAndTime(context, '2026-10-06T19:30:00.000Z'),
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a player this phone blocked shows as blocked', (tester) async {
    await _pump(
      tester,
      reactors: [
        _reactor('p-sara', 'Sara', 'like', DateTime.utc(2026, 10, 6, 19)),
      ],
      blocked: const <String, String>{'sara': 'Sara'},
    );

    await _openCell(tester, 'p-me');

    final Finder row = find.byKey(const Key('reactionSheet.reactor.p-sara'));
    expect(row, findsOneWidget);
    expect(
      find.descendant(of: row, matching: find.text(blockedPlayerLabel)),
      findsOneWidget,
    );
    expect(find.text('Sara'), findsNothing);
  });

  testWidgets('a player without a name is listed as unnamed', (tester) async {
    await _pump(
      tester,
      reactors: [_reactor('p-x', '', 'sad', DateTime.utc(2026, 10, 6, 19))],
    );

    await _openCell(tester, 'p-me');

    final BuildContext context = tester.element(
      find.byKey(const Key('reactionSheet.reactors')),
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('reactionSheet.reactor.p-x')),
        matching: find.text(
          AppLocalizations.of(context).fixturePredictionsUnnamed,
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('nobody reacting shows no list, and the counts stay', (
    tester,
  ) async {
    await _pump(tester);

    await _openCell(tester, 'p-me');

    expect(find.byKey(const Key('reactionSheet.reactors')), findsNothing);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('reactionSheet.count.fire')))
          .data,
      '2',
    );
  });

  testWidgets('a refused answer shows no list, and the counts stay', (
    tester,
  ) async {
    final _Server server = await _pump(tester, reactorsStatus: 409);

    await _openCell(tester, 'p-me');

    expect(server.count(_myReactorsPath), 1);
    expect(find.byKey(const Key('reactionSheet.reactors')), findsNothing);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('reactionSheet.count.fire')))
          .data,
      '2',
    );
  });

  testWidgets('another player sheet never asks for the list', (tester) async {
    final _Server server = await _pump(
      tester,
      reactors: [
        _reactor('p-sara', 'Sara', 'clap', DateTime.utc(2026, 10, 6, 19)),
      ],
    );

    await _openCell(tester, 'p-khaled');

    expect(server.count(_myReactorsPath), 0);
    expect(find.byKey(const Key('reactionSheet.reactors')), findsNothing);
  });

  testWidgets('a long list scrolls to its last row at 360px and text x2', (
    tester,
  ) async {
    await _pump(
      tester,
      textScale: 2,
      reactors: [
        for (var i = 0; i < 30; i++)
          _reactor(
            'p-r$i',
            'Player number $i with a rather long name',
            predictionReactionKinds[i % predictionReactionKinds.length],
            DateTime.utc(2026, 10, 6, 19).subtract(Duration(minutes: i)),
          ),
      ],
    );

    await _openCell(tester, 'p-me');

    final Finder scrollable = find.descendant(
      of: find.byKey(const Key('reactionSheet.reactors')),
      matching: find.byType(Scrollable),
    );
    final Finder last = find.byKey(const Key('reactionSheet.reactor.p-r29'));
    await tester.scrollUntilVisible(last, 200, scrollable: scrollable);
    expect(last, findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
