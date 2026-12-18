/// The words of a duel member whose name is gone (NKsqd10r4): never the raw
/// id, in the outcome line or on its own.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/leaderboards/group_duel_texts.dart';

GroupDuelDayPairDto _duel({
  String? firstName,
  String? secondName,
  int firstPoints = 0,
  int secondPoints = 0,
}) => GroupDuelDayPairDto(
  first: 'u-1',
  firstName: firstName,
  firstPoints: firstPoints,
  second: 'u-2',
  secondName: secondName,
  secondPoints: secondPoints,
  result: GroupDuelDayPairDto.resultDraw,
);

void main() {
  test('a missing or blank name is a former member', () {
    expect(groupDuelMemberName(null), groupDuelFormerMember);
    expect(groupDuelMemberName('   '), groupDuelFormerMember);
  });

  test('a name is kept, trimmed', () {
    expect(groupDuelMemberName('  سالم '), 'سالم');
  });

  test('the outcome never shows a raw id', () {
    final String first = groupDuelOutcomeLabel(
      _duel(firstPoints: 5, secondPoints: 2),
    );
    final String second = groupDuelOutcomeLabel(
      _duel(firstPoints: 1, secondPoints: 4),
    );
    expect(first, 'فاز $groupDuelFormerMember');
    expect(second, 'فاز $groupDuelFormerMember');
    expect(first, isNot(contains('u-1')));
    expect(second, isNot(contains('u-2')));
  });

  // NKsqd16
  test('the last duel is said from the member side, own points first', () {
    GroupDuelLastDuelDto duel(
      String outcome,
      int own,
      int other, {
      String? name = 'ناصر',
    }) => GroupDuelLastDuelDto(
      opponentId: 'u-2',
      opponentName: name,
      outcome: outcome,
      ownPoints: own,
      opponentPoints: other,
    );

    expect(
      groupDuelLastDuelLabel(duel(GroupDuelLastDuelDto.outcomeLoss, 3, 6)),
      'آخر مواجهة: خسر أمام ناصر 3–6',
    );
    expect(
      groupDuelLastDuelLabel(duel(GroupDuelLastDuelDto.outcomeWin, 9, 4)),
      'آخر مواجهة: فاز على ناصر 9–4',
    );
    expect(
      groupDuelLastDuelLabel(duel(GroupDuelLastDuelDto.outcomeDraw, 5, 5)),
      'آخر مواجهة: تعادل مع ناصر 5–5',
    );
  });

  // NKsqd16
  test('the last duel never shows a raw id and says nothing when unknown', () {
    final String? former = groupDuelLastDuelLabel(
      const GroupDuelLastDuelDto(
        opponentId: 'u-2',
        outcome: GroupDuelLastDuelDto.outcomeWin,
        ownPoints: 2,
        opponentPoints: 1,
      ),
    );
    expect(former, contains(groupDuelFormerMember));
    expect(former, isNot(contains('u-2')));
    expect(groupDuelLastDuelLabel(null), isNull);
    expect(
      groupDuelLastDuelLabel(
        const GroupDuelLastDuelDto(
          opponentId: 'u-2',
          outcome: 'forfeit',
          ownPoints: 0,
          opponentPoints: 0,
        ),
      ),
      isNull,
    );
  });

  test('the outcome names the winner when the name is known', () {
    expect(
      groupDuelOutcomeLabel(
        _duel(firstName: 'محمد', firstPoints: 3, secondPoints: 0),
      ),
      'فاز محمد',
    );
  });
}
