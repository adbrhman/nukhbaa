// NKwag01
/// The text of a league's standings for WhatsApp (wag01): the places as
/// given, ties sharing one, an empty board giving nothing, the period named
/// in words, and the invitation link last.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/groups/league_standings_text.dart';

const String _link = 'https://example.test/?league=ABCD23EFGH';

void main() {
  test('lists the players in the order given, the link last', () {
    final String? text = leagueStandingsText(
      groupName: 'الأصدقاء',
      periodLabel: leagueDayLabel(DateTime(2026, 12, 17), isToday: true),
      lines: const <LeagueStandingLine>[
        LeagueStandingLine(rank: 1, name: 'لاعب أ', score: '9'),
        LeagueStandingLine(rank: 2, name: 'لاعب ب', score: '6'),
        LeagueStandingLine(rank: 3, name: 'لاعب ج', score: '3'),
      ],
      inviteLink: _link,
    );

    expect(
      text,
      'ترتيب شلة «الأصدقاء» · اليوم 17 ديسمبر\n'
      '1. لاعب أ — 9\n'
      '2. لاعب ب — 6\n'
      '3. لاعب ج — 3\n'
      '\n'
      'انضم: $_link',
    );
  });

  test('players level on points keep the one place the server gave', () {
    final String? text = leagueStandingsText(
      groupName: 'الأصدقاء',
      periodLabel: leagueMonthLabel(DateTime(2026, 12, 5)),
      lines: const <LeagueStandingLine>[
        LeagueStandingLine(rank: 1, name: 'لاعب أ', score: '9'),
        LeagueStandingLine(rank: 1, name: 'لاعب ب', score: '9'),
        LeagueStandingLine(rank: 3, name: 'لاعب ج', score: '3'),
      ],
      inviteLink: _link,
    );

    expect(text, contains('\n1. لاعب أ — 9\n1. لاعب ب — 9\n3. لاعب ج — 3\n'));
  });

  test('an empty board gives no text', () {
    expect(
      leagueStandingsText(
        groupName: 'الأصدقاء',
        periodLabel: leagueMonthLabel(DateTime(2026, 12, 5)),
        lines: const <LeagueStandingLine>[],
        inviteLink: _link,
      ),
      isNull,
    );
  });

  test('a blank name is written as a plain player and a name is trimmed', () {
    final String? text = leagueStandingsText(
      groupName: 'الأصدقاء',
      periodLabel: 'الدورة 2',
      lines: const <LeagueStandingLine>[
        LeagueStandingLine(rank: 1, name: '  ', score: '7'),
        LeagueStandingLine(rank: 2, name: ' سارة ', score: '4'),
      ],
      inviteLink: _link,
    );

    expect(text, contains('\n1. لاعب — 7\n2. سارة — 4\n'));
  });

  test('the periods are named in words', () {
    expect(leagueMonthLabel(DateTime(2026, 12, 5)), 'شهر ديسمبر');
    expect(leagueMonthLabel(DateTime(2026, 1, 31)), 'شهر يناير');
    expect(
      leagueDayLabel(DateTime(2026, 12, 17), isToday: true),
      'اليوم 17 ديسمبر',
    );
    expect(
      leagueDayLabel(DateTime(2026, 12, 16), isToday: false),
      'يوم 16 ديسمبر',
    );
    expect(leagueWeekLabel('2026-12-14'), 'الأسبوع من 14 ديسمبر');
    expect(leagueWeekLabel('not a date'), 'الأسبوع');
    expect(leagueCycleLabel(3), 'الدورة 3');
  });
}
