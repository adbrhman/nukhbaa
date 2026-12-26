/// NKtg09c: from January 2027 groups 1 to 16 play for the elite cup, and
/// groups 10 to 16 are stored in division 2.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/h2h/h2h_texts.dart';
import 'package:mobile/features/h2h/widgets/h2h_share_cards.dart';

void main() {
  const String january = '2027-01-01';

  test('groups 1 to 16 are elite, 17 on are not', () {
    expect(h2hIsEliteGroup(january, 1, 8), isTrue);
    expect(h2hIsEliteGroup(january, 2, 6), isTrue);
    expect(h2hIsEliteGroup(january, 2, 7), isFalse);
    expect(h2hIsEliteGroup('2026-12-01', 2, 0), isFalse);
  });

  test('the words of January say sixteen', () {
    expect(h2hEliteCountWords(january), 'الست عشرة');
    expect(h2hDivisionTally(january, 1, 16), 'المجموعات 1 إلى 16: 16');
    expect(h2hDivisionTally(january, 2, 3), 'المجموعات 17 فما بعدها: 3');
  });

  test('the elite groups come in number order', () {
    H2hAdminGroupDto group(String id, int division, int index) =>
        H2hAdminGroupDto(
          leagueId: id,
          division: division,
          groupIndex: index,
          capacity: 12,
          promotionZone: 2,
          relegationZone: 0,
          standings: const <H2hStandingDto>[],
        );
    final H2hAdminGroupsDto data = H2hAdminGroupsDto(
      monthStart: january,
      drawn: true,
      isPilot: false,
      seatedCount: 0,
      rounds: const <H2hRoundDto>[],
      groups: <H2hAdminGroupDto>[
        group('g-17', 2, 7),
        group('g-10', 2, 0),
        group('g-1', 1, 0),
      ],
    );

    expect(
      h2hEliteGroupsOf(data).map((H2hAdminGroupDto g) => g.leagueId).toList(),
      <String>['g-1', 'g-10'],
    );
  });
}
