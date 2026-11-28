// NK362D_01
import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'h2h_fakes.dart';

const _group = H2hLeagueId('33333333-3333-4333-8333-3333333333e1');
final _november = DateTime.utc(2026, 11);
final _december = DateTime.utc(2026, 12);

/// One elite group of four players drawn in [month], read four days in.
AdminGetH2hGroups _useCase(DateTime month) {
  final leagues = FakeH2hLeagueStore()
    ..months[month] = H2hMonthInfo(
      monthStart: month,
      isPilot: false,
      seatedCount: 4,
    )
    ..drawn[month] = <H2hDrawnGroup>[
      H2hDrawnGroup(
        leagueId: _group,
        group: H2hDrawGroup(
          division: H2hDivision.first,
          groupIndex: 0,
          seats: [
            for (var s = 0; s < 4; s++)
              H2hDrawSeat(userId: userNo(s + 1), slot: s),
          ],
        ),
      ),
    ];
  final sheets = FakeH2hSheetReader()
    ..sheets[_group] = H2hGroupSheet(
      members: [
        for (var s = 0; s < 4; s++)
          H2hMember(userId: userNo(s + 1), slot: s, joinedAt: month),
      ],
      scores: const <H2hRoundScore>[],
      settledRounds: const <int>{},
      voidRounds: const <int>{},
    );
  return AdminGetH2hGroups(
    leagues: leagues,
    rounds: FakeH2hRoundStore(),
    sheets: sheets,
    profiles: NamingProfiles(),
    clock: AtClock(month.add(const Duration(days: 4, hours: 12))),
  );
}

void main() {
  group('the cup places the admin read shows for an elite group', () {
    test('November 2026: the first three, nobody goes down', () async {
      final result = await _useCase(_november)(
        principal: admin,
        day: _november,
      );

      final group = (result as Ok<H2hAdminMonth>).value.groups.single;
      expect(group.promotionZone, 3);
      expect(group.relegationZone, 0);
    });

    test('December 2026: the first two of the bracket', () async {
      final result = await _useCase(_december)(
        principal: admin,
        day: _december,
      );

      final group = (result as Ok<H2hAdminMonth>).value.groups.single;
      expect(group.promotionZone, 2);
      expect(group.relegationZone, 0);
    });
  });
}
