/// The crest the owner uploaded for a team (script 401a2): `TeamLogo` draws
/// it by the team's id, ahead of the club's crest by name; the team's disc
/// stays when the phone holds no file for that id, and while a card is
/// captured to be shared.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/crests/club_crests.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/core/ui/team_logo.dart';

import '../../support/team_marks.dart';

const String _team = '3f2504e0-4f89-41d3-9a0c-0305e82c3301';
const String _otherTeam = '6ba7b810-9dad-41d1-80b4-00c04fd430c8';

const Key _uploaded = ValueKey<String>('teamLogo.crest.team:$_team');
const Key _club = ValueKey<String>('teamLogo.crest.arsenal');

Widget _app(ClubCrests crests, Widget logo) => MaterialApp(
  theme: AppTheme.light,
  builder: (context, child) => ClubCrestScope(crests: crests, child: child!),
  home: Scaffold(body: Center(child: logo)),
);

void main() {
  testWidgets('the crest uploaded for the team is drawn by its id', (
    tester,
  ) async {
    final ClubCrests crests = await crestsHoldingTeams(<String>[_team]);
    addTearDown(crests.dispose);

    await tester.pumpWidget(
      _app(
        crests,
        const TeamLogo(
          displayName: 'Zed United',
          size: 34,
          crestTeamId: _team,
          brandColor: Colors.red,
        ),
      ),
    );

    expect(find.byKey(_uploaded), findsOneWidget);
  });

  testWidgets('a team the phone holds no upload for keeps its disc', (
    tester,
  ) async {
    final ClubCrests crests = await crestsHoldingTeams(<String>[_team]);
    addTearDown(crests.dispose);

    await tester.pumpWidget(
      _app(
        crests,
        const TeamLogo(
          displayName: 'Quux Town',
          size: 34,
          crestTeamId: _otherTeam,
          brandColor: Colors.red,
        ),
      ),
    );

    expect(find.byKey(_uploaded), findsNothing);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('the uploaded crest wins over the club crest of the same team', (
    tester,
  ) async {
    final ClubCrests crests = await crestsHoldingTeams(
      <String>[_team],
      slugs: <String>['arsenal'],
    );
    addTearDown(crests.dispose);

    await tester.pumpWidget(
      _app(
        crests,
        const TeamLogo(
          displayName: 'Arsenal',
          size: 34,
          crestSlug: 'arsenal',
          crestTeamId: _team,
          brandColor: Colors.red,
        ),
      ),
    );

    final ImageProvider drawn = tester.widget<Image>(find.byType(Image)).image;
    final ImageProvider base = drawn is ResizeImage
        ? drawn.imageProvider
        : drawn;
    expect(base, same(crests.imageOf(null, teamId: _team)));
    expect(base, isNot(same(crests.imageOf('arsenal'))));
  });

  testWidgets('with no upload for the team, the club crest is drawn', (
    tester,
  ) async {
    final ClubCrests crests = await crestsHoldingTeams(
      const <String>[],
      slugs: <String>['arsenal'],
    );
    addTearDown(crests.dispose);

    await tester.pumpWidget(
      _app(
        crests,
        const TeamLogo(
          displayName: 'Arsenal',
          size: 34,
          crestSlug: 'arsenal',
          crestTeamId: _team,
          brandColor: Colors.red,
        ),
      ),
    );

    expect(find.byKey(_club), findsOneWidget);
    expect(find.byKey(_uploaded), findsNothing);
  });

  testWidgets('a card captured to be shared draws the disc, then the crest', (
    tester,
  ) async {
    final ClubCrests crests = await crestsHoldingTeams(<String>[_team]);
    addTearDown(crests.dispose);
    await tester.pumpWidget(
      _app(
        crests,
        const TeamLogo(
          displayName: 'Zed United',
          size: 34,
          crestTeamId: _team,
          brandColor: Colors.red,
        ),
      ),
    );

    crests.hideForSharing();
    await tester.pump();
    expect(find.byKey(_uploaded), findsNothing);

    crests.showAfterSharing();
    await tester.pump();
    expect(find.byKey(_uploaded), findsOneWidget);
  });
}
